#!/usr/bin/env node

import { existsSync, readFileSync } from 'node:fs'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'
import { MAX_VERSION_CODE } from '../ci/release-tag.mjs'

const SCRIPT_DIR = dirname(fileURLToPath(import.meta.url))
const ROOT = process.env.ZAPAR_ROOT ? resolve(process.env.ZAPAR_ROOT) : join(SCRIPT_DIR, '..', '..')
const VERSION_FILE = join(ROOT, 'release', 'version.json')

const VERSION_NAME_PATTERN = /^[0-9]+\.[0-9]+\.[0-9]+$/

export const validateVersionFile = ({ version }) => {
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

  return errors
}

const main = () => {
  if (!existsSync(VERSION_FILE)) {
    console.error('release-version guard failed:')
    console.error('- release/version.json is missing')
    return 1
  }

  let version
  try {
    version = JSON.parse(readFileSync(VERSION_FILE, 'utf8'))
  } catch (error) {
    console.error('release-version guard failed:')
    console.error(`- release/version.json is not valid JSON: ${error.message}`)
    return 1
  }

  const errors = validateVersionFile({ version })

  if (errors.length > 0) {
    console.error('release-version guard failed:')
    for (const error of errors) {
      console.error(`- ${error}`)
    }
    return 1
  }

  console.log(
    `release-version guard passed (${version.versionName}, base ${version.versionCodeBase}, ready ${version.ready}).`,
  )
  return 0
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exit(main())
}
