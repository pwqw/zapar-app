#!/usr/bin/env node

import { execFileSync } from 'node:child_process'
import { existsSync, readFileSync, readdirSync } from 'node:fs'
import { basename, dirname, join, relative, resolve } from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'

const SCRIPT_DIR = dirname(fileURLToPath(import.meta.url))
const ROOT = process.env.ZAPAR_ROOT ? resolve(process.env.ZAPAR_ROOT) : join(SCRIPT_DIR, '..', '..')

export const PACKAGE_ID = 'ar.zap.app'

const IDENTITY_PATTERNS = {
  applicationId: /\bapplicationId\s*(?:=\s*)?["']([^"']+)["']/g,
  namespace: /\bnamespace\s*(?:=\s*)?["']([^"']+)["']/g,
}

const FORBIDDEN_IGNORE_PATHS = [
  'android/app/upload-keystore.jks',
  'android/app/release.keystore',
  'android/key.properties',
  '.env',
  'android/local.properties',
]

const collectFiles = (directory, predicate) => {
  if (!existsSync(directory)) {
    return []
  }

  const files = []
  for (const entry of readdirSync(directory, { withFileTypes: true })) {
    const fullPath = join(directory, entry.name)

    if (entry.isDirectory()) {
      if (entry.name === 'build' || entry.name === '.gradle') {
        continue
      }
      files.push(...collectFiles(fullPath, predicate))
    } else if (entry.isFile() && predicate(entry.name)) {
      files.push(fullPath)
    }
  }

  return files
}

export const validateAndroidIdentity = entries => {
  const errors = []
  const seen = { applicationId: 0, namespace: 0 }

  for (const { path, content } of entries) {
    for (const [key, pattern] of Object.entries(IDENTITY_PATTERNS)) {
      pattern.lastIndex = 0

      for (const match of content.matchAll(pattern)) {
        seen[key] += 1
        const value = match[1].trim()

        if (value !== PACKAGE_ID) {
          errors.push(`${path}: ${key} must be ${PACKAGE_ID}, found ${value}`)
        }
      }
    }
  }

  for (const key of Object.keys(seen)) {
    if (seen[key] === 0) {
      errors.push(`android: no ${key} declaration found`)
    }
  }

  return errors
}

export const parseBundleIdentifiers = content => {
  const identifiers = []
  const pattern = /PRODUCT_BUNDLE_IDENTIFIER\s*=\s*"?([^";\n]+)"?\s*;/g

  for (const match of content.matchAll(pattern)) {
    identifiers.push(match[1].trim().replace(/^"|"$/g, ''))
  }

  return identifiers
}

export const validateIosBundleIds = entries => {
  const errors = []
  let count = 0

  for (const { path, content } of entries) {
    for (const identifier of parseBundleIdentifiers(content)) {
      count += 1
      if (identifier !== PACKAGE_ID) {
        errors.push(`${path}: PRODUCT_BUNDLE_IDENTIFIER must be ${PACKAGE_ID}, found ${identifier}`)
      }
    }
  }

  if (count === 0) {
    errors.push('ios: no PRODUCT_BUNDLE_IDENTIFIER declaration found')
  }

  return errors
}

export const isForbiddenPath = path => {
  const name = basename(path)

  return (
    /\.(?:jks|keystore)$/i.test(name) ||
    name === 'key.properties' ||
    name === '.env' ||
    path.replace(/\\/g, '/').endsWith('android/local.properties')
  )
}

export const findForbiddenTracked = files => files.filter(isForbiddenPath)

export const missingIgnorePatterns = (root = ROOT, paths = FORBIDDEN_IGNORE_PATHS) => {
  const missing = []

  for (const path of paths) {
    try {
      execFileSync('git', ['-C', root, 'check-ignore', '-q', '--no-index', '--', path], {
        stdio: ['ignore', 'ignore', 'ignore'],
      })
    } catch {
      missing.push(path)
    }
  }

  return missing
}

export const trackedFiles = (root = ROOT) => {
  const output = execFileSync('git', ['-C', root, 'ls-files', '-z'], { encoding: 'utf8' })
  return output.split('\0').filter(Boolean)
}

const main = () => {
  const errors = []

  const androidEntries = collectFiles(
    join(ROOT, 'android'),
    name => name.endsWith('.gradle') || name.endsWith('.gradle.kts'),
  ).map(path => ({ path: relative(ROOT, path), content: readFileSync(path, 'utf8') }))

  errors.push(...validateAndroidIdentity(androidEntries))

  const iosEntries = collectFiles(
    join(ROOT, 'ios'),
    name => name.endsWith('.pbxproj') || name.endsWith('.xcconfig'),
  ).map(path => ({ path: relative(ROOT, path), content: readFileSync(path, 'utf8') }))

  if (existsSync(join(ROOT, 'ios'))) {
    errors.push(...validateIosBundleIds(iosEntries))
  }

  let tracked = []
  try {
    tracked = trackedFiles()
  } catch (error) {
    errors.push(`android: cannot list tracked files: ${error.message}`)
  }

  for (const path of findForbiddenTracked(tracked)) {
    errors.push(`forbidden secret material is committed: ${path}`)
  }

  for (const path of missingIgnorePatterns()) {
    errors.push(`.gitignore does not ignore ${path}`)
  }

  if (errors.length > 0) {
    console.error('package-identity guard failed:')
    for (const error of errors) {
      console.error(`- ${error}`)
    }
    return 1
  }

  console.log(`package-identity guard passed (${PACKAGE_ID}).`)
  return 0
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exit(main())
}
