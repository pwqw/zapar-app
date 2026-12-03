import assert from 'node:assert/strict'
import test from 'node:test'
import { MAX_VERSION_CODE, parseReleaseTag, validateReleaseTag } from './release-tag.mjs'

const version = { versionName: '2.2.10', versionCodeBase: 2_020_600_001, ready: true }

const validate = overrides =>
  validateReleaseTag({
    tag: 'zapar_v2.2.10-1',
    version,
    tagsExisting: [],
    isAncestor: true,
    isAnnotated: true,
    remoteTags: [],
    dryRun: false,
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
  const result = validate({
    tag: 'zapar_v2.2.10-2',
    tagsExisting: ['zapar_v2.2.10-1'],
  })

  assert.equal(result.ok, true)
  assert.equal(result.versionCode, 2_020_600_002)
})

test('accepts the bare tag as revision 1', () => {
  const result = validate({ tag: 'zapar_v2.2.10' })

  assert.equal(result.ok, true)
  assert.equal(parseReleaseTag('zapar_v2.2.10').revision, 1)
})

test('rejects an invalid tag format', () => {
  const result = validate({ tag: 'v2.2.10' })

  assert.equal(result.ok, false)
  assert.match(result.errors[0], /does not match/)
})

test('rejects a version that differs from release/version.json', () => {
  const result = validate({ tag: 'zapar_v2.2.11-1' })

  assert.equal(result.ok, false)
  assert.ok(result.errors.some(error => /does not match versionName/.test(error)))
})

test('rejects an out-of-order subversion', () => {
  const result = validate({
    tag: 'zapar_v2.2.10-3',
    tagsExisting: ['zapar_v2.2.10-1'],
  })

  assert.equal(result.ok, false)
  assert.ok(result.errors.some(error => /out of order/.test(error)))
})

test('rejects a gap in the existing subversion history', () => {
  const result = validate({
    tag: 'zapar_v2.2.10-4',
    tagsExisting: ['zapar_v2.2.10-1', 'zapar_v2.2.10-3'],
  })

  assert.equal(result.ok, false)
  assert.ok(result.errors.some(error => /skip revision 2/.test(error)))
})

test('rejects a lightweight tag', () => {
  const result = validate({ isAnnotated: false })

  assert.equal(result.ok, false)
  assert.ok(result.errors.some(error => /must be annotated/.test(error)))
})

test('rejects a tag outside main', () => {
  const result = validate({ isAncestor: false })

  assert.equal(result.ok, false)
  assert.ok(result.errors.some(error => /not an ancestor of main/.test(error)))
})

test('rejects a tag that already exists on the remote', () => {
  const result = validate({ remoteTags: ['zapar_v2.2.10-1'] })

  assert.equal(result.ok, false)
  assert.ok(result.errors.some(error => /already exists on the remote/.test(error)))
})

test('rejects a versionCode above the 2.1B ceiling', () => {
  const result = validate({
    tag: 'zapar_v2.2.10-2',
    version: { ...version, versionCodeBase: MAX_VERSION_CODE },
    tagsExisting: ['zapar_v2.2.10-1'],
  })

  assert.equal(result.ok, false)
  assert.ok(result.errors.some(error => /exceeds/.test(error)))
})

test('rejects an unready version for a real tag push', () => {
  const result = validate({ version: { ...version, ready: false }, allowUnready: false })

  assert.equal(result.ok, false)
  assert.ok(result.errors.some(error => /not ready/.test(error)))
})

test('allows an unready version only in a dry run with ALLOW_UNREADY', () => {
  const unready = { ...version, ready: false }

  assert.equal(
    validate({ version: unready, dryRun: true, allowUnready: false }).ok,
    false,
  )
  assert.equal(
    validate({ version: unready, dryRun: true, allowUnready: true }).ok,
    true,
  )
  assert.equal(
    validate({ version: unready, dryRun: true, allowUnready: true, isAnnotated: false }).ok,
    false,
  )
})

test('rejects a version older than an existing tag', () => {
  const result = validate({
    tag: 'zapar_v2.2.10-1',
    tagsExisting: ['zapar_v2.2.11-1'],
  })

  assert.equal(result.ok, false)
  assert.ok(result.errors.some(error => /older than existing/.test(error)))
})
