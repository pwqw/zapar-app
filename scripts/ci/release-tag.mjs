#!/usr/bin/env node

import { execFileSync } from 'node:child_process'
import { appendFileSync, readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { pathToFileURL } from 'node:url'

export const RELEASE_TAG_PATTERN = /^zapar_v([0-9]+)\.([0-9]+)\.([0-9]+)(?:-([1-9][0-9]*))?$/
export const MAX_VERSION_CODE = 2_100_000_000

export function parseReleaseTag(tag) {
  const match = RELEASE_TAG_PATTERN.exec(tag)

  if (!match) {
    return null
  }

  const [, major, minor, patch, revision] = match

  return {
    version: `${major}.${minor}.${patch}`,
    revision: revision === undefined ? 1 : Number(revision),
  }
}

export function normalizeVersion(rawVersion) {
  if (typeof rawVersion !== 'string') {
    return ''
  }

  return rawVersion.trim().replace(/^v/, '')
}

const compareVersions = (left, right) => {
  const leftParts = left.split('.').map(Number)
  const rightParts = right.split('.').map(Number)

  for (let index = 0; index < 3; index += 1) {
    if (leftParts[index] !== rightParts[index]) {
      return leftParts[index] < rightParts[index] ? -1 : 1
    }
  }

  return 0
}

const normalizeVersionInput = version => {
  if (typeof version === 'string') {
    return { versionName: normalizeVersion(version), versionCodeBase: null, ready: true }
  }

  return {
    versionName: normalizeVersion(version?.versionName ?? version?.version ?? ''),
    versionCodeBase: version?.versionCodeBase,
    ready: version?.ready === true,
  }
}

/**
 * Pure release-tag validator. Every git fact is passed in so the same rules run
 * in CI, in a dispatch dry run and in the unit tests.
 */
export function validateReleaseTag({
  tag,
  version,
  tagsExisting = [],
  isAncestor = true,
  isAnnotated = true,
  remoteTags = [],
  dryRun = false,
  allowUnready = process.env.ALLOW_UNREADY === '1',
  allowRemoteTag = false,
}) {
  const errors = []
  const parsed = parseReleaseTag(tag)
  const current = normalizeVersionInput(version)

  if (parsed === null) {
    return {
      ok: false,
      parsed: null,
      versionCode: null,
      errors: [`tag ${tag} does not match zapar_vX.Y.Z or zapar_vX.Y.Z-Y`],
    }
  }

  if (!current.versionName) {
    errors.push('release/version.json is missing versionName')
  } else if (parsed.version !== current.versionName) {
    errors.push(`tag version ${parsed.version} does not match versionName ${current.versionName}`)
  }

  if (!current.ready && !(dryRun && allowUnready)) {
    errors.push(
      'release/version.json is not ready (set ready to true, or ALLOW_UNREADY=1 only for a dry run)',
    )
  }

  if (!Number.isInteger(current.versionCodeBase)) {
    errors.push('release/version.json versionCodeBase must be an integer')
  } else if (current.versionCodeBase < 1 || current.versionCodeBase > MAX_VERSION_CODE) {
    errors.push(`versionCodeBase ${current.versionCodeBase} is outside [1, ${MAX_VERSION_CODE}]`)
  }

  if (!isAnnotated) {
    errors.push('the release tag must be annotated')
  }

  if (!isAncestor) {
    errors.push('the tagged commit is not an ancestor of main')
  }

  if (!allowRemoteTag && remoteTags.includes(tag)) {
    errors.push(`tag ${tag} already exists on the remote`)
  }

  const existing = tagsExisting
    .filter(existingTag => existingTag !== tag)
    .map(existingTag => parseReleaseTag(existingTag))
    .filter(existingTag => existingTag !== null)

  const sameVersion = existing.filter(existingTag => existingTag.version === parsed.version)
  const revisions = sameVersion.map(existingTag => existingTag.revision)
  const maxRevision = revisions.length === 0 ? 0 : Math.max(...revisions)
  const expectedRevision = maxRevision + 1

  if (parsed.revision !== expectedRevision) {
    errors.push(
      `subversion ${tag} is out of order; expected revision ${expectedRevision} for ${parsed.version}`,
    )
  }

  if (revisions.length > 0) {
    const unique = new Set(revisions)
    if (unique.size !== revisions.length) {
      errors.push(`existing tags for ${parsed.version} reuse a revision and therefore a versionCode`)
    }

    for (let revision = 1; revision <= maxRevision; revision += 1) {
      if (!unique.has(revision)) {
        errors.push(`existing tags for ${parsed.version} skip revision ${revision}`)
      }
    }
  }

  const newerVersion = existing
    .map(existingTag => existingTag.version)
    .filter(existingVersion => compareVersions(existingVersion, parsed.version) > 0)
    .sort(compareVersions)
    .at(-1)

  if (newerVersion) {
    errors.push(`tag version ${parsed.version} is older than existing tag version ${newerVersion}`)
  }

  let versionCode = null
  if (Number.isInteger(current.versionCodeBase)) {
    versionCode = current.versionCodeBase + (parsed.revision - 1)
    const maxExistingCode =
      maxRevision === 0 ? 0 : current.versionCodeBase + (maxRevision - 1)

    if (versionCode > MAX_VERSION_CODE) {
      errors.push(`versionCode ${versionCode} exceeds the ${MAX_VERSION_CODE} ceiling`)
    }

    if (versionCode <= maxExistingCode) {
      errors.push(`versionCode ${versionCode} is not greater than existing versionCode ${maxExistingCode}`)
    }
  }

  return {
    ok: errors.length === 0,
    parsed,
    versionCode,
    errors,
  }
}

export function collectGitFacts({ tag, mainRef, repo, dryRun = false, tagPush = false }) {
  const git = (args, { allowFail = false } = {}) => {
    try {
      return execFileSync('git', args, {
        cwd: repo,
        encoding: 'utf8',
        stdio: ['ignore', 'pipe', 'pipe'],
      }).trim()
    } catch (error) {
      if (allowFail) {
        return null
      }

      throw error
    }
  }

  const exists = git(['rev-parse', '--verify', '--quiet', `refs/tags/${tag}`], { allowFail: true })
  const tagType = exists ? git(['cat-file', '-t', `refs/tags/${tag}`]) : null
  const tagCommit = exists ? git(['rev-list', '-n', '1', tag]) : null
  const tagsExisting = (git(['tag', '--list', 'zapar_v*']) || '').split('\n').filter(Boolean)

  let isAncestor = false
  if (tagCommit) {
    try {
      execFileSync('git', ['merge-base', '--is-ancestor', `${tagCommit}^{commit}`, mainRef], {
        cwd: repo,
        stdio: ['ignore', 'ignore', 'pipe'],
      })
      isAncestor = true
    } catch (error) {
      if (error.status !== 1) {
        throw error
      }
    }
  } else if (dryRun) {
    // A dispatch dry run may derive a tag that has not been cut yet.
    isAncestor = true
  }

  const remoteOutput = git(['ls-remote', '--tags', 'origin'], { allowFail: true }) ?? ''
  const remoteTags = [
    ...new Set(
      remoteOutput
        .split('\n')
        .map(line => line.split('\t')[1] ?? '')
        .map(ref => ref.replace(/^refs\/tags\//, '').replace(/\^\{\}$/, ''))
        .filter(ref => RELEASE_TAG_PATTERN.test(ref)),
    ),
  ]

  return {
    tagType,
    exists: Boolean(exists),
    isAnnotated: tagType === 'tag',
    isAncestor,
    tagsExisting,
    remoteTags: tagPush ? remoteTags.filter(remoteTag => remoteTag !== tag) : remoteTags,
  }
}

export function parseArguments(argv) {
  const options = {
    tag: '',
    versionFile: 'release/version.json',
    mainRef: 'origin/main',
    repo: process.cwd(),
    dryRun: false,
    allowUnready: false,
    githubOutput: '',
    tagPush: false,
    help: false,
  }
  const positional = []

  for (let index = 0; index < argv.length; index += 1) {
    const argument = argv[index]

    if (argument === '--help' || argument === '-h') {
      options.help = true
    } else if (argument === '--version-file') {
      options.versionFile = argv[++index] ?? ''
    } else if (argument === '--main-ref') {
      options.mainRef = argv[++index] ?? ''
    } else if (argument === '--repo') {
      options.repo = argv[++index] ?? ''
    } else if (argument === '--github-output') {
      options.githubOutput = argv[++index] ?? ''
    } else if (argument === '--dry-run') {
      options.dryRun = true
    } else if (argument === '--allow-unready') {
      options.allowUnready = true
    } else if (argument === '--tag-push') {
      options.tagPush = true
    } else if (argument.startsWith('--')) {
      throw new Error(`unknown option: ${argument}`)
    } else {
      positional.push(argument)
    }
  }

  options.tag = positional[0] ?? ''
  if (positional.length > 1) {
    throw new Error(`unexpected argument: ${positional[1]}`)
  }

  return options
}

function usage() {
  return `Usage: node scripts/ci/release-tag.mjs <tag> [options]

Validates a zapar release tag:
  - format zapar_vX.Y.Z or zapar_vX.Y.Z-Y;
  - X.Y.Z equals release/version.json versionName;
  - release/version.json is ready (or ALLOW_UNREADY=1 in a dry run);
  - the tag object is annotated and its commit is an ancestor of main;
  - the tag does not exist on origin;
  - -Y is the next revision of the version;
  - versionCode = versionCodeBase + (Y - 1), monotonic and <= 2100000000.

Options:
  --version-file <path>   Version file (default: release/version.json).
  --main-ref <ref>        Main ref for ancestry (default: origin/main).
  --repo <path>           Repository (default: current directory).
  --dry-run               Allow a not-yet-cut tag; readiness still needs ALLOW_UNREADY=1.
  --allow-unready         Equivalent to ALLOW_UNREADY=1.
  --tag-push              Ignore the tag being validated in the remote list.
  --github-output <file>  Append version_name, version_code and tag to a GITHUB_OUTPUT file.
  --help                  Show this help.
`
}

const printGithubOutput = (file, result, tag) => {
  if (!file) {
    return
  }

  appendFileSync(
    file,
    `version_name=${result.parsed?.version ?? ''}\nversion_code=${result.versionCode ?? ''}\ntag=${tag}\n`,
  )
}

function main() {
  let options
  try {
    options = parseArguments(process.argv.slice(2))
  } catch (error) {
    process.stderr.write(`${error.message}\n\n${usage()}`)
    return 1
  }

  if (options.help) {
    process.stdout.write(usage())
    return 0
  }

  if (!options.tag) {
    process.stderr.write(`a tag is required\n\n${usage()}`)
    return 1
  }

  let version
  try {
    version = JSON.parse(readFileSync(resolve(options.repo, options.versionFile), 'utf8'))
  } catch (error) {
    process.stderr.write(`cannot read ${options.versionFile}: ${error.message}\n`)
    return 1
  }

  let facts
  try {
    facts = collectGitFacts({
      tag: options.tag,
      mainRef: options.mainRef,
      repo: options.repo,
      dryRun: options.dryRun,
      tagPush: options.tagPush,
    })
  } catch (error) {
    process.stderr.write(`cannot inspect git state: ${error.message}\n`)
    return 1
  }

  const allowUnready = options.allowUnready || process.env.ALLOW_UNREADY === '1'
  const result = validateReleaseTag({
    tag: options.tag,
    version,
    tagsExisting: facts.tagsExisting,
    isAncestor: facts.isAncestor,
    isAnnotated: facts.exists ? facts.isAnnotated : options.dryRun,
    remoteTags: facts.remoteTags,
    dryRun: options.dryRun,
    allowUnready,
    allowRemoteTag: options.tagPush,
  })

  process.stdout.write(`tag:         ${options.tag}\n`)
  process.stdout.write(`version:     ${normalizeVersion(version.versionName)}\n`)
  process.stdout.write(`revision:    ${result.parsed?.revision ?? '(invalid)'}\n`)
  process.stdout.write(`versionCode: ${result.versionCode ?? '(invalid)'}\n`)
  process.stdout.write(`annotated:   ${facts.exists ? (facts.isAnnotated ? 'yes' : 'no') : 'n/a (dry run)'}\n`)
  process.stdout.write(`on main:     ${facts.isAncestor ? 'yes' : 'no'}\n`)

  if (!result.ok) {
    for (const error of result.errors) {
      process.stderr.write(`ERROR: ${error}\n`)
    }
    return 1
  }

  printGithubOutput(options.githubOutput, result, options.tag)
  process.stdout.write('OK: release tag is valid.\n')
  return 0
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exit(main())
}
