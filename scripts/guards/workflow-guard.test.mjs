import assert from 'node:assert/strict'
import { spawnSync } from 'node:child_process'
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join, resolve } from 'node:path'
import test from 'node:test'
import { jobNames, parseOnBlock, validateWorkflowSet } from './workflow-guard.mjs'

const script = resolve('scripts/guards/workflow-guard.mjs')

const pipeline = `name: CI
on:
  pull_request:
  push:
    branches: [main]
  workflow_dispatch:
jobs:
  guards:
    runs-on: ubuntu-latest
  format:
    runs-on: ubuntu-latest
  analyze:
    runs-on: ubuntu-latest
  test:
    runs-on: ubuntu-latest
  build-web:
    runs-on: ubuntu-latest
`

const release = `name: Release
on:
  push:
    tags:
      - 'zapar_v*'
  workflow_dispatch:
    inputs:
      dry_run:
        type: boolean
        default: true
jobs:
  validate:
    runs-on: ubuntu-latest
`

const screenshots = `name: Screenshots
on:
  workflow_dispatch:
  pull_request:
    paths:
      - 'lib/**'
strategy:
  matrix:
    include:
      - form_factor: phone
      - form_factor: tablet7
      - form_factor: tablet10
steps:
  - uses: reactivecircus/android-emulator-runner@v2
    with:
      api-level: 34
      arch: x86_64
`

const writeWorkflows = root => {
  mkdirSync(join(root, '.github', 'workflows'), { recursive: true })
  writeFileSync(join(root, '.github', 'workflows', 'pipeline.yml'), pipeline)
  writeFileSync(join(root, '.github', 'workflows', 'release.yml'), release)
  writeFileSync(join(root, '.github', 'workflows', 'screenshots.yml'), screenshots)
}

const run = root => spawnSync(process.execPath, [script], {
  encoding: 'utf8',
  env: { ...process.env, ZAPAR_ROOT: root },
})

test('parses the on: block without swallowing later keys', () => {
  const block = parseOnBlock(release)

  assert.match(block, /zapar_v\*/)
  assert.match(block, /workflow_dispatch/)
  assert.doesNotMatch(block, /jobs:/)
})

test('lists pipeline jobs at two-space indentation', () => {
  assert.deepEqual(jobNames(pipeline), ['guards', 'format', 'analyze', 'test', 'build-web'])
})

test('accepts the expected workflow set', () => {
  assert.deepEqual(validateWorkflowSet({ pipeline, release, screenshots }), [])
})

test('rejects a release trigger with push to main', () => {
  const broken = release.replace("  push:\n    tags:\n      - 'zapar_v*'", '  push:\n    branches: [main]')
  const errors = validateWorkflowSet({ pipeline, release: broken, screenshots })

  assert.ok(errors.some(error => /push to main/.test(error)))
})

test('rejects a release without a tag trigger or with pull_request', () => {
  const broken = release.replace("    tags:\n      - 'zapar_v*'", '    branches: [main]').replace(
    '  workflow_dispatch:',
    '  pull_request:\n  workflow_dispatch:',
  )
  const errors = validateWorkflowSet({ pipeline, release: broken, screenshots })

  assert.ok(errors.some(error => /pull_request/.test(error)))
  assert.ok(errors.some(error => /zapar_v\*/.test(error)))
})

test('rejects a pipeline missing a required job', () => {
  const broken = pipeline.replace('  analyze:\n    runs-on: ubuntu-latest\n', '')
  const errors = validateWorkflowSet({ pipeline: broken, release, screenshots })

  assert.ok(errors.some(error => /missing analyze job/.test(error)))
})

test('rejects a screenshots matrix without a form factor', () => {
  const broken = screenshots.replace('      - form_factor: tablet10\n', '')
  const errors = validateWorkflowSet({ pipeline, release, screenshots: broken })

  assert.ok(errors.some(error => /missing tablet10/.test(error)))
})

test('rejects PACKAGE_NAME in release.yml', () => {
  const errors = validateWorkflowSet({
    pipeline,
    release: `${release}      packageName: \${{ secrets.PACKAGE_NAME }}\n`,
    screenshots,
  })

  assert.ok(errors.some(error => /PACKAGE_NAME/.test(error)))
})

test('fails from the CLI when a workflow file is missing', () => {
  const root = mkdtempSync(join(tmpdir(), 'zapar-workflows-'))
  try {
    writeWorkflows(root)
    rmSync(join(root, '.github', 'workflows', 'screenshots.yml'))
    const result = run(root)
    assert.equal(result.status, 1)
    assert.match(result.stderr, /screenshots\.yml is missing/)
  } finally {
    rmSync(root, { recursive: true, force: true })
  }
})

test('passes from the CLI with the expected files', () => {
  const root = mkdtempSync(join(tmpdir(), 'zapar-workflows-'))
  try {
    writeWorkflows(root)
    const result = run(root)
    assert.equal(result.status, 0, result.stderr)
    assert.match(result.stdout, /passed/)
  } finally {
    rmSync(root, { recursive: true, force: true })
  }
})
