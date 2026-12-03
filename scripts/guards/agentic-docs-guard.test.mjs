import assert from 'node:assert/strict'
import { spawnSync } from 'node:child_process'
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join, resolve } from 'node:path'
import test from 'node:test'
import {
  checkDocReferences,
  checkRelativeLinks,
  findDocReferences,
  findRelativeLinks,
  parseFrontmatter,
  validateDoc,
} from './agentic-docs-guard.mjs'

const script = resolve('scripts/guards/agentic-docs-guard.mjs')

const createRoot = () => mkdtempSync(join(tmpdir(), 'zapar-docs-'))

const run = root => spawnSync(process.execPath, [script], {
  encoding: 'utf8',
  env: { ...process.env, ZAPAR_ROOT: root },
})

const writeDocs = root => {
  mkdirSync(join(root, 'docs', 'zapar'), { recursive: true })
  writeFileSync(
    join(root, 'docs', 'zapar', 'a.md'),
    '---\ndescription: First page\n---\n\nSee [B](b.md).\n',
  )
  writeFileSync(join(root, 'docs', 'zapar', 'b.md'), '---\ndescription: Second page\n---\n\n# B\n')
  writeFileSync(
    join(root, 'docs', 'AGENTS.md'),
    '---\ndescription: Docs rules\n---\n\nRead [A](zapar/a.md).\n',
  )
  writeFileSync(
    join(root, 'AGENTS.md'),
    '# Agents\n\nRead docs/zapar/a.md and [B](docs/zapar/b.md).\n',
  )
}

test('parseFrontmatter reads both line endings and strips quotes', () => {
  const frontmatter = parseFrontmatter('---\ndescription: "Hello"\r\n---\r\n# Body')

  assert.equal(frontmatter.description, 'Hello')
})

test('validateDoc requires a non-empty description', () => {
  assert.deepEqual(validateDoc('---\ndescription: ok\n---\n', 'a.md'), [])
  assert.match(validateDoc('# no frontmatter\n', 'a.md')[0], /missing YAML frontmatter/)
  assert.match(validateDoc('---\ndescription:\n---\n', 'a.md')[0], /non-empty description/)
})

test('AGENTS.md may omit frontmatter but cannot declare an empty description', () => {
  assert.deepEqual(validateDoc('# Agents\n', 'AGENTS.md', { required: false }), [])
  assert.match(
    validateDoc('---\ndescription:\n---\n', 'AGENTS.md', { required: false })[0],
    /non-empty description/,
  )
})

test('findRelativeLinks ignores external and anchor links', () => {
  const links = findRelativeLinks(
    '[a](a.md) [b](https://example.com) [c](#section) [d](./docs/x.md#frag)',
  )

  assert.deepEqual([...links].sort(), ['./docs/x.md#frag', 'a.md'])
})

test('checkRelativeLinks reports a missing target', () => {
  const root = createRoot()
  try {
    const errors = checkRelativeLinks(join(root, 'AGENTS.md'), '[x](missing.md)', root)
    assert.match(errors[0], /does not resolve/)
  } finally {
    rmSync(root, { recursive: true, force: true })
  }
})

test('findDocReferences extracts docs/zapar paths only', () => {
  const references = findDocReferences('Read docs/zapar/a.md, docs/zapar/features/00.md and docs/other.md.')

  assert.deepEqual([...references].sort(), ['docs/zapar/a.md', 'docs/zapar/features/00.md'])
})

test('checkDocReferences reports a missing docs/zapar path', () => {
  const root = createRoot()
  try {
    assert.match(checkDocReferences('See docs/zapar/missing.md', root)[0], /missing path/)
  } finally {
    rmSync(root, { recursive: true, force: true })
  }
})

test('passes on a complete docs tree', () => {
  const root = createRoot()
  try {
    writeDocs(root)
    const result = run(root)
    assert.equal(result.status, 0, result.stderr)
    assert.match(result.stdout, /passed/)
  } finally {
    rmSync(root, { recursive: true, force: true })
  }
})

test('fails when a docs page has no frontmatter', () => {
  const root = createRoot()
  try {
    writeDocs(root)
    writeFileSync(join(root, 'docs', 'zapar', 'c.md'), '# No frontmatter\n')
    const result = run(root)
    assert.equal(result.status, 1)
    assert.match(result.stderr, /c\.md: missing YAML frontmatter/)
  } finally {
    rmSync(root, { recursive: true, force: true })
  }
})

test('fails when a relative docs link is broken', () => {
  const root = createRoot()
  try {
    writeDocs(root)
    writeFileSync(join(root, 'docs', 'zapar', 'a.md'), '---\ndescription: A\n---\n\n[B](gone.md)\n')
    const result = run(root)
    assert.equal(result.status, 1)
    assert.match(result.stderr, /relative link does not resolve: gone\.md/)
  } finally {
    rmSync(root, { recursive: true, force: true })
  }
})

test('fails when AGENTS.md references a missing docs/zapar path', () => {
  const root = createRoot()
  try {
    writeDocs(root)
    writeFileSync(join(root, 'AGENTS.md'), '# Agents\n\nRead docs/zapar/missing.md.\n')
    const result = run(root)
    assert.equal(result.status, 1)
    assert.match(result.stderr, /docs\/zapar\/missing\.md/)
  } finally {
    rmSync(root, { recursive: true, force: true })
  }
})

test('skips while docs/zapar/ does not exist', () => {
  const root = createRoot()
  try {
    const result = run(root)
    assert.equal(result.status, 0)
    assert.match(result.stdout, /skipped/)
  } finally {
    rmSync(root, { recursive: true, force: true })
  }
})
