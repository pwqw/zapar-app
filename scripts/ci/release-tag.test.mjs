import assert from 'node:assert/strict'
import test from 'node:test'
import {
  MAX_VERSION_CODE,
  parseArguments,
  parseReleaseTag,
  validateReleaseTag,
} from './release-tag.mjs'

const version = { versionName: '2.2.10', versionCodeBase: 2_020_600_001, ready: true }

const validate = overrides =>
  validateReleaseTag({
    tag: 'zapar_v2.2.10-1',
    version,
    dryRun: false,
    allowUnready: false,
    ...overrides,
  })

test('accepts the first revision and computes the base versionCode', () => {
  const result = validate({})

  assert.equal(result.ok, true)
  assert.equal(result.parsed.version, '2.2.10')
  assert.equal(result.parsed.revision, 1)
  assert.equal(result.versionCode, 2_020_600_001)
})

test('accepts the next revision and increments the versionCode', () => {
  const result = validate({ tag: 'zapar_v2.2.10-2' })

  assert.equal(result.ok, true)
  assert.equal(result.versionCode, 2_020_600_002)
})

test('accepts a revision far above one', () => {
  const result = validate({ tag: 'zapar_v2.2.10-9' })

  assert.equal(result.ok, true)
  assert.equal(result.versionCode, 2_020_600_009)
})

test('rejects a bare tag', () => {
  const result = validate({ tag: 'zapar_v2.2.10' })

  assert.equal(result.ok, false)
  assert.match(result.errors[0], /does not match/)
  assert.equal(parseReleaseTag('zapar_v2.2.10'), null)
})

test('rejects revision zero', () => {
  assert.equal(parseReleaseTag('zapar_v2.2.10-0'), null)
  assert.equal(validate({ tag: 'zapar_v2.2.10-0' }).ok, false)
})

test('rejects a zero-padded revision', () => {
  assert.equal(parseReleaseTag('zapar_v2.2.10-01'), null)
})

test('rejects an invalid tag format', () => {
  const result = validate({ tag: 'v2.2.10-1' })

  assert.equal(result.ok, false)
  assert.match(result.errors[0], /does not match/)
})

test('rejects a version that differs from release/version.json', () => {
  const result = validate({ tag: 'zapar_v2.2.11-1' })

  assert.equal(result.ok, false)
  assert.ok(result.errors.some(error => /does not match versionName/.test(error)))
})

test('rejects a missing versionName', () => {
  const result = validate({ version: { ...version, versionName: '' } })

  assert.equal(result.ok, false)
  assert.ok(result.errors.some(error => /missing versionName/.test(error)))
})

test('rejects a non-integer versionCodeBase', () => {
  const result = validate({ version: { ...version, versionCodeBase: '2020600001' } })

  assert.equal(result.ok, false)
  assert.ok(result.errors.some(error => /versionCodeBase must be an integer/.test(error)))
})

test('rejects a versionCodeBase below one', () => {
  const result = validate({ version: { ...version, versionCodeBase: 0 } })

  assert.equal(result.ok, false)
  assert.ok(result.errors.some(error => /outside \[1,/.test(error)))
})

test('rejects a versionCode above the 2.1B ceiling', () => {
  const result = validate({
    tag: 'zapar_v2.2.10-2',
    version: { ...version, versionCodeBase: MAX_VERSION_CODE },
  })

  assert.equal(result.ok, false)
  assert.ok(result.errors.some(error => /versionCode .* outside/.test(error)))
})

test('rejects an unready version for a real tag push', () => {
  const result = validate({ version: { ...version, ready: false }, allowUnready: false })

  assert.equal(result.ok, false)
  assert.ok(result.errors.some(error => /not ready/.test(error)))
})

test('allows an unready version only in a dry run with ALLOW_UNREADY', () => {
  const unready = { ...version, ready: false }

  assert.equal(validate({ version: unready, dryRun: true, allowUnready: false }).ok, false)
  assert.equal(validate({ version: unready, dryRun: true, allowUnready: true }).ok, true)
  assert.equal(validate({ version: unready, dryRun: false, allowUnready: true }).ok, false)
})

test('parses the only supported options', () => {
  const options = parseArguments([
    'zapar_v2.2.10-1',
    '--version-file',
    'custom.json',
    '--repo',
    '/tmp/repo',
    '--github-output',
    'out.txt',
    '--dry-run',
    '--allow-unready',
  ])

  assert.equal(options.tag, 'zapar_v2.2.10-1')
  assert.equal(options.versionFile, 'custom.json')
  assert.equal(options.repo, '/tmp/repo')
  assert.equal(options.githubOutput, 'out.txt')
  assert.equal(options.dryRun, true)
  assert.equal(options.allowUnready, true)
})

test('rejects unknown options', () => {
  assert.throws(() => parseArguments(['zapar_v2.2.10-1', '--not-an-option']), /unknown option/)
  assert.throws(() => parseArguments(['zapar_v2.2.10-1', '--tag-push']), /unknown option/)
})
