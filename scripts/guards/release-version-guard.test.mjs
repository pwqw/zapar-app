import assert from 'node:assert/strict'
import { execFileSync, spawnSync } from 'node:child_process'
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join, resolve } from 'node:path'
import test from 'node:test'
import { MAX_VERSION_CODE } from '../ci/release-tag.mjs'
import { validateVersionFile } from './release-version-guard.mjs'

const script = resolve('scripts/guards/release-version-guard.mjs')

const version = { versionName: '2.2.10', versionCodeBase: 2_020_600_001, ready: false }

const createRoot = (data = version) => {
  const root = mkdtempSync(join(tmpdir(), 'zapar-release-version-'))
  mkdirSync(join(root, 'release'))
  writeFileSync(join(root, 'release', 'version.json'), `${JSON.stringify(data, null, 2)}\n`)
  execFileSync('git', ['init', '-b', 'main'], { cwd: root, stdio: 'ignore' })
  execFileSync('git', ['config', 'user.email', 'test@example.com'], { cwd: root })
  execFileSync('git', ['config', 'user.name', 'Test'], { cwd: root })
  writeFileSync(join(root, 'base.txt'), 'base\n')
  execFileSync('git', ['add', '.'], { cwd: root })
  execFileSync('git', ['commit', '--no-verify', '-m', 'base'], { cwd: root, stdio: 'ignore' })
  return root
}

const run = root => spawnSync(process.execPath, [script], {
  encoding: 'utf8',
  env: { ...process.env, ZAPAR_ROOT: root },
})

test('accepts the initial version file', () => {
  assert.deepEqual(validateVersionFile({ version }), [])
})

test('rejects a malformed versionName', () => {
  const errors = validateVersionFile({ version: { ...version, versionName: '2.2' } })
  assert.ok(errors.some(error => /X\.Y\.Z/.test(error)))
})

test('rejects versionCodeBase outside the allowed range', () => {
  assert.ok(validateVersionFile({ version: { ...version, versionCodeBase: 0 } }).length > 0)
  assert.ok(
    validateVersionFile({ version: { ...version, versionCodeBase: MAX_VERSION_CODE + 1 } }).length > 0,
  )
})

test('rejects a non-boolean ready flag', () => {
  const errors = validateVersionFile({ version: { ...version, ready: 'yes' } })
  assert.ok(errors.some(error => /ready must be a boolean/.test(error)))
})

test('accepts a contiguous rebuild history for the same version', () => {
  assert.deepEqual(
    validateVersionFile({
      version: { ...version, versionCodeBase: 100 },
      tagsExisting: ['zapar_v2.2.10-1', 'zapar_v2.2.10-2'],
    }),
    [],
  )
})

test('rejects a gap in the tagged rebuild history', () => {
  const errors = validateVersionFile({
    version: { ...version, versionCodeBase: 100 },
    tagsExisting: ['zapar_v2.2.10-1', 'zapar_v2.2.10-3'],
  })
  assert.ok(errors.some(error => /skip revision 2/.test(error)))
})

test('rejects a version older than an existing tag', () => {
  const errors = validateVersionFile({
    version,
    tagsExisting: ['zapar_v2.2.11-1'],
  })
  assert.ok(errors.some(error => /older than existing/.test(error)))
})

test('rejects a next versionCode above the ceiling', () => {
  const errors = validateVersionFile({
    version: { ...version, versionCodeBase: MAX_VERSION_CODE - 1 },
    tagsExisting: ['zapar_v2.2.10-1', 'zapar_v2.2.10-2'],
  })
  assert.ok(errors.some(error => /exceeds/.test(error)))
})

test('passes from the CLI with the initial file', () => {
  const root = createRoot()
  try {
    const result = run(root)
    assert.equal(result.status, 0, result.stderr)
    assert.match(result.stdout, /passed/)
  } finally {
    rmSync(root, { recursive: true, force: true })
  }
})

test('fails from the CLI when release/version.json is absent', () => {
  const root = mkdtempSync(join(tmpdir(), 'zapar-release-version-'))
  try {
    const result = run(root)
    assert.equal(result.status, 1)
    assert.match(result.stderr, /release\/version\.json is missing/)
  } finally {
    rmSync(root, { recursive: true, force: true })
  }
})
