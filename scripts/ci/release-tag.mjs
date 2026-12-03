#!/usr/bin/env node

import { appendFileSync, readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { pathToFileURL } from 'node:url'

export const RELEASE_TAG_PATTERN = /^zapar_v([0-9]+)\.([0-9]+)\.([0-9]+)-([1-9][0-9]*)$/
export const MAX_VERSION_CODE = 2_100_000_000

export function parseReleaseTag(tag) {
  const match = typeof tag === 'string' ? RELEASE_TAG_PATTERN.exec(tag) : null

  if (!match) {
    return null
  }

  const [, major, minor, patch, revision] = match

  return {
    version: `${major}.${minor}.${patch}`,
    revision: Number(revision),
  }
}

export function normalizeVersion(rawVersion) {
  if (typeof rawVersion !== 'string') {
    return ''
  }

  return rawVersion.trim().replace(/^v/, '')
}

/**
 * Pure release-tag filter. Only the facts the release needs are checked: the
 * tag shape, the version name, readiness and the versionCode bounds.
 */
export function validateReleaseTag({
  tag,
  version,
  dryRun = false,
  allowUnready = process.env.ALLOW_UNREADY === '1',
}) {
  const errors = []
  const parsed = parseReleaseTag(tag)
  const versionName = normalizeVersion(version?.versionName)
  const versionCodeBase = version?.versionCodeBase

  if (parsed === null) {
    return {
      ok: false,
      parsed: null,
      versionCode: null,
      errors: [`tag ${tag} does not match zapar_vX.Y.Z-Y with Y >= 1`],
    }
  }

  if (!versionName) {
    errors.push('release/version.json is missing versionName')
  } else if (parsed.version !== versionName) {
    errors.push(`tag version ${parsed.version} does not match versionName ${versionName}`)
  }

  if (version?.ready !== true && !(dryRun && allowUnready)) {
    errors.push(
      'release/version.json is not ready (set ready to true, or ALLOW_UNREADY=1 only for a dry run)',
    )
  }

  let versionCode = null
  if (!Number.isInteger(versionCodeBase)) {
    errors.push('release/version.json versionCodeBase must be an integer')
  } else {
    versionCode = versionCodeBase + (parsed.revision - 1)

    if (versionCodeBase < 1 || versionCodeBase > MAX_VERSION_CODE) {
      errors.push(`versionCodeBase ${versionCodeBase} is outside [1, ${MAX_VERSION_CODE}]`)
    }

    if (versionCode < 1 || versionCode > MAX_VERSION_CODE) {
      errors.push(`versionCode ${versionCode} is outside [1, ${MAX_VERSION_CODE}]`)
    }
  }

  return {
    ok: errors.length === 0,
    parsed,
    versionCode,
    errors,
  }
}

export function parseArguments(argv) {
  const options = {
    tag: '',
    versionFile: 'release/version.json',
    repo: process.cwd(),
    dryRun: false,
    allowUnready: false,
    githubOutput: '',
    help: false,
  }
  const positional = []

  for (let index = 0; index < argv.length; index += 1) {
    const argument = argv[index]

    if (argument === '--help' || argument === '-h') {
      options.help = true
    } else if (argument === '--version-file') {
      options.versionFile = argv[++index] ?? ''
    } else if (argument === '--repo') {
      options.repo = argv[++index] ?? ''
    } else if (argument === '--github-output') {
      options.githubOutput = argv[++index] ?? ''
    } else if (argument === '--dry-run') {
      options.dryRun = true
    } else if (argument === '--allow-unready') {
      options.allowUnready = true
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

Filters a zapar release tag:
  - format zapar_vX.Y.Z-Y with Y >= 1;
  - X.Y.Z equals release/version.json versionName;
  - release/version.json is ready (or ALLOW_UNREADY=1 in a dry run);
  - versionCode = versionCodeBase + (Y - 1) is in [1, 2100000000].

Options:
  --version-file <path>   Version file (default: release/version.json).
  --repo <path>           Repository (default: current directory).
  --dry-run               Allow a not-yet-cut tag; readiness still needs ALLOW_UNREADY=1.
  --allow-unready         Equivalent to ALLOW_UNREADY=1.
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

  const result = validateReleaseTag({
    tag: options.tag,
    version,
    dryRun: options.dryRun,
    allowUnready: options.allowUnready || process.env.ALLOW_UNREADY === '1',
  })

  process.stdout.write(`tag:         ${options.tag}\n`)
  process.stdout.write(`version:     ${normalizeVersion(version.versionName)}\n`)
  process.stdout.write(`revision:    ${result.parsed?.revision ?? '(invalid)'}\n`)
  process.stdout.write(`versionCode: ${result.versionCode ?? '(invalid)'}\n`)
  process.stdout.write(`ready:       ${version.ready === true ? 'yes' : 'no'}\n`)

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
