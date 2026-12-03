import assert from 'node:assert/strict'
import { execFileSync, spawnSync } from 'node:child_process'
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join, resolve } from 'node:path'
import test from 'node:test'
import { computeAnchorCounts } from './layer-manifest-guard.mjs'

const script = resolve('scripts/guards/layer-manifest-guard.mjs')

const git = (cwd, ...args) => execFileSync('git', args, { cwd, encoding: 'utf8' })

const createRoot = ({ refs = true } = {}) => {
  const root = mkdtempSync(join(tmpdir(), 'zapar-layers-'))
  mkdirSync(join(root, 'docs', 'zapar'), { recursive: true })

  git(root, 'init', '-b', 'main')
  git(root, 'config', 'user.email', 'test@example.com')
  git(root, 'config', 'user.name', 'Test')
  writeFileSync(join(root, 'upstream.txt'), 'upstream\n')
  git(root, 'add', '.')
  git(root, 'commit', '--no-verify', '-m', 'upstream')

  writeFileSync(join(root, 'base.txt'), 'base\n')
  git(root, 'add', '.')
  git(root, 'commit', '--no-verify', '-m', 'base')
  if (refs) git(root, 'tag', 'base/zapar')

  writeFileSync(join(root, 'a.txt'), 'a\n')
  writeFileSync(join(root, 'b.txt'), 'b\n')
  git(root, 'add', '.')
  git(root, 'commit', '--no-verify', '-m', 'feat/a')
  if (refs) git(root, 'tag', 'feat/a')

  writeFileSync(
    join(root, 'docs', 'zapar', 'layers.json'),
    `${JSON.stringify(
      {
        schema: 1,
        base: 'base/zapar',
        layers: [
          { index: 0, anchor: 'base/zapar' },
          { index: 1, anchor: 'feat/a' },
        ],
      },
      null,
      2,
    )}\n`,
  )
  writeFileSync(
    join(root, 'docs', 'zapar', 'layers.upstream.json'),
    `${JSON.stringify({ schema: 1, base: 'base/zapar', seams: {} }, null, 2)}\n`,
  )

  return root
}

const run = (root, ...args) => spawnSync(process.execPath, [script, ...args], {
  encoding: 'utf8',
  env: { ...process.env, ZAPAR_ROOT: root },
})

const layersOf = root => JSON.parse(readFileSync(join(root, 'docs', 'zapar', 'layers.json'), 'utf8'))

test('computes path and line counts from an anchor', () => {
  const root = createRoot()
  try {
    assert.deepEqual(computeAnchorCounts(root, 'base/zapar'), { paths: 1, added: 1, deleted: 0 })
    assert.deepEqual(computeAnchorCounts(root, 'feat/a'), { paths: 2, added: 2, deleted: 0 })
  } finally {
    rmSync(root, { recursive: true, force: true })
  }
})

test('--write regenerates counts and the check passes afterwards', () => {
  const root = createRoot()
  try {
    const written = run(root, '--write')
    assert.equal(written.status, 0, written.stderr)

    const layers = layersOf(root)
    assert.deepEqual(layers.layers[0].counts, { paths: 1, added: 1, deleted: 0 })
    assert.deepEqual(layers.layers[1].counts, { paths: 2, added: 2, deleted: 0 })

    const checked = run(root)
    assert.equal(checked.status, 0, checked.stderr)
    assert.match(checked.stdout, /passed/)
  } finally {
    rmSync(root, { recursive: true, force: true })
  }
})

test('fails when counts drift from the anchor delta', () => {
  const root = createRoot()
  try {
    assert.equal(run(root, '--write').status, 0)
    const layers = layersOf(root)
    layers.layers[1].counts.paths = 99
    writeFileSync(join(root, 'docs', 'zapar', 'layers.json'), `${JSON.stringify(layers, null, 2)}\n`)

    const result = run(root)
    assert.equal(result.status, 1)
    assert.match(result.stderr, /counts\.paths is 99, expected 2/)
  } finally {
    rmSync(root, { recursive: true, force: true })
  }
})

test('fails when counts are missing in check mode', () => {
  const root = createRoot()
  try {
    const result = run(root)
    assert.equal(result.status, 1)
    assert.match(result.stderr, /counts are missing/)
  } finally {
    rmSync(root, { recursive: true, force: true })
  }
})

test('fails on a gap in the layer indices', () => {
  const root = createRoot()
  try {
    assert.equal(run(root, '--write').status, 0)
    const layers = layersOf(root)
    layers.layers[1].index = 2
    writeFileSync(join(root, 'docs', 'zapar', 'layers.json'), `${JSON.stringify(layers, null, 2)}\n`)

    const result = run(root)
    assert.equal(result.status, 1)
    assert.match(result.stderr, /indices must be contiguous/)
  } finally {
    rmSync(root, { recursive: true, force: true })
  }
})

test('fails on a duplicated or invalid anchor', () => {
  const root = createRoot()
  try {
    const layers = layersOf(root)
    layers.layers[1].anchor = 'base/zapar'
    writeFileSync(join(root, 'docs', 'zapar', 'layers.json'), `${JSON.stringify(layers, null, 2)}\n`)

    const duplicate = run(root)
    assert.equal(duplicate.status, 1)
    assert.match(duplicate.stderr, /declared more than once/)

    layers.layers[1].anchor = 'fix/nope'
    writeFileSync(join(root, 'docs', 'zapar', 'layers.json'), `${JSON.stringify(layers, null, 2)}\n`)

    const invalid = run(root)
    assert.equal(invalid.status, 1)
    assert.match(invalid.stderr, /anchor must be base\/zapar or feat/)
  } finally {
    rmSync(root, { recursive: true, force: true })
  }
})

test('fails on an upstream manifest with the wrong schema', () => {
  const root = createRoot()
  try {
    writeFileSync(
      join(root, 'docs', 'zapar', 'layers.upstream.json'),
      `${JSON.stringify({ schema: 2, seams: {} }, null, 2)}\n`,
    )
    const result = run(root)
    assert.equal(result.status, 1)
    assert.match(result.stderr, /schema must be 1/)
  } finally {
    rmSync(root, { recursive: true, force: true })
  }
})

test('skips delta checks when the anchors are not available', () => {
  const root = createRoot({ refs: false })
  try {
    const result = run(root)
    assert.equal(result.status, 0)
    assert.match(result.stdout, /skipped delta checks/)
  } finally {
    rmSync(root, { recursive: true, force: true })
  }
})
