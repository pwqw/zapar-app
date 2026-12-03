#!/usr/bin/env node

import { execFileSync } from 'node:child_process'
import { existsSync, readFileSync } from 'node:fs'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'
import { MAX_VERSION_CODE, parseReleaseTag } from '../ci/release-tag.mjs'

const SCRIPT_DIR = dirname(fileURLToPath(import.meta.url))
const ROOT = process.env.ZAPAR_ROOT ? resolve(process.env.ZAPAR_ROOT) : join(SCRIPT_DIR, '..', '..')
const VERSION_FILE = join(ROOT, 'release', 'version.json')

const VERSION_NAME_PATTERN = /^[0-9]+\.[0-9]+\.[0-9]+$/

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

export const validateVersionFile = ({ version, tagsExisting = [] }) => {
  const errors = []

  if (!version || typeof version !== 'object' || Array.isArray(version)) {
    return ['release/version.json must contain a JSON object']
  }

  if (typeof version.versionName !== 'string' || !VERSION_NAME_PATTERN.test(version.versionName)) {
    errors.push('versionName must be a string in X.Y.Z form')
  }

  if (!Number.isInteger(version.versionCodeBase)) {
    errors.push('versionCodeBase must be an integer')
  } else if (version.versionCodeBase < 1 || version.versionCodeBase > MAX_VERSION_CODE) {
    errors.push(`versionCodeBase must be in [1, ${MAX_VERSION_CODE}]`)
  }

  if (typeof version.ready !== 'boolean') {
    errors.push('ready must be a boolean')
  }

  const parsedTags = tagsExisting
    .map(tag => ({ tag, parsed: parseReleaseTag(tag) }))
    .filter(entry => entry.parsed !== null)

  const sameVersion = parsedTags.filter(entry => entry.parsed.version === version.versionName)
  const revisions = sameVersion.map(entry => entry.parsed.revision)
  const maxRevision = revisions.length === 0 ? 0 : Math.max(...revisions)

  if (revisions.length > 0) {
    const unique = new Set(revisions)
    if (unique.size !== revisions.length) {
      errors.push(`existing tags for ${version.versionName} reuse a revision`)
    }

    for (let revision = 1; revision <= maxRevision; revision += 1) {
      if (!unique.has(revision)) {
        errors.push(`existing tags for ${version.versionName} skip revision ${revision}`)
      }
    }
  }

  const newer = parsedTags
    .filter(entry => compareVersions(entry.parsed.version, version.versionName) > 0)
    .map(entry => entry.parsed.version)
    .sort(compareVersions)
    .at(-1)

  if (newer) {
    errors.push(`versionName ${version.versionName} is older than existing tag version ${newer}`)
  }

  if (Number.isInteger(version.versionCodeBase)) {
    const nextVersionCode = version.versionCodeBase + maxRevision
    const maxExistingCode =
      maxRevision === 0 ? 0 : version.versionCodeBase + (maxRevision - 1)

    if (nextVersionCode > MAX_VERSION_CODE) {
      errors.push(`next versionCode ${nextVersionCode} exceeds the ${MAX_VERSION_CODE} ceiling`)
    }

    if (version.ready === true && nextVersionCode <= maxExistingCode) {
      errors.push(`ready version would reuse versionCode ${nextVersionCode}`)
    }
  }

  return errors
}

const readVersion = () => {
  if (!existsSync(VERSION_FILE)) {
    return { missing: true }
  }

  try {
    return { version: JSON.parse(readFileSync(VERSION_FILE, 'utf8')) }
  } catch (error) {
    return { parseError: error.message }
  }
}

const main = () => {
  if (!existsSync(VERSION_FILE)) {
    console.error('release-version guard failed:')
    console.error('- release/version.json is missing')
    return 1
  }

  const loaded = readVersion()
  if (loaded.parseError) {
    console.error('release-version guard failed:')
    console.error(`- release/version.json is not valid JSON: ${loaded.parseError}`)
    return 1
  }

  let tagsExisting = []
  try {
    tagsExisting = execFileSync('git', ['-C', ROOT, 'tag', '--list', 'zapar_v*'], {
      encoding: 'utf8',
    })
      .split('\n')
      .map(tag => tag.trim())
      .filter(Boolean)
  } catch (error) {
    console.error('release-version guard failed:')
    console.error(`- cannot list git tags: ${error.message}`)
    return 1
  }

  const errors = validateVersionFile({ version: loaded.version, tagsExisting })

  if (errors.length > 0) {
    console.error('release-version guard failed:')
    for (const error of errors) {
      console.error(`- ${error}`)
    }
    return 1
  }

  console.log(
    `release-version guard passed (${loaded.version.versionName}, base ${loaded.version.versionCodeBase}, ready ${loaded.version.ready}).`,
  )
  return 0
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exit(main())
}
