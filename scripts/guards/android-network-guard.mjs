#!/usr/bin/env node

import { existsSync, readFileSync, readdirSync } from 'node:fs'
import { dirname, join, relative, resolve } from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'

const SCRIPT_DIR = dirname(fileURLToPath(import.meta.url))
const ROOT = process.env.ZAPAR_ROOT ? resolve(process.env.ZAPAR_ROOT) : join(SCRIPT_DIR, '..', '..')
const MANIFEST = join(ROOT, 'android', 'app', 'src', 'main', 'AndroidManifest.xml')
const NETWORK_CONFIG = join(
  ROOT,
  'android',
  'app',
  'src',
  'main',
  'res',
  'xml',
  'network_security_config.xml',
)
const IOS_PLIST = join(ROOT, 'ios', 'Runner', 'Info.plist')
const LIB = join(ROOT, 'lib')

export const NETWORK_CONFIG_REFERENCE =
  'android:networkSecurityConfig="@xml/network_security_config"'

const collectDartFiles = directory => {
  if (!existsSync(directory)) {
    return []
  }

  const files = []
  for (const entry of readdirSync(directory, { withFileTypes: true })) {
    const fullPath = join(directory, entry.name)

    if (entry.isDirectory()) {
      if (entry.name === 'build' || entry.name === '.dart_tool') {
        continue
      }
      files.push(...collectDartFiles(fullPath))
    } else if (entry.isFile() && entry.name.endsWith('.dart')) {
      files.push(fullPath)
    }
  }

  return files
}

export const validateManifest = (content, path) => {
  const errors = []

  if (/usesCleartextTraffic/.test(content)) {
    errors.push(`${path}: usesCleartextTraffic is deprecated, use the network security config`)
  }

  if (!content.includes(NETWORK_CONFIG_REFERENCE)) {
    errors.push(`${path}: missing ${NETWORK_CONFIG_REFERENCE}`)
  }

  return errors
}

export const validateNetworkConfig = (content, path) => {
  const errors = []
  const baseConfig = content.match(/<base-config\b([^>]*)>([\s\S]*?)<\/base-config>/)

  if (!baseConfig) {
    errors.push(`${path}: missing <base-config>`)
  } else {
    if (!/cleartextTrafficPermitted\s*=\s*"true"/.test(baseConfig[1])) {
      errors.push(`${path}: <base-config> must permit cleartext traffic`)
    }

    if (!/<certificates\b[^>]*\bsrc\s*=\s*"system"/.test(baseConfig[2])) {
      errors.push(`${path}: <base-config> must trust the system certificates`)
    }
  }

  const deniesApiHost = Array.from(content.matchAll(/<domain-config\b([^>]*)>([\s\S]*?)<\/domain-config>/g))
    .filter(match => /cleartextTrafficPermitted\s*=\s*"false"/.test(match[1]))
    .some(match => /<domain\b[^>]*>\s*zap\.ar\s*<\/domain>/.test(match[2]))

  if (!deniesApiHost) {
    errors.push(`${path}: missing a <domain-config cleartextTrafficPermitted="false"> for zap.ar`)
  }

  return errors
}

export const validateDartSources = entries => {
  const errors = []

  for (const { path, content } of entries) {
    if (/badCertificateCallback/.test(content)) {
      errors.push(`${path}: badCertificateCallback is not allowed`)
    }
  }

  return errors
}

export const validateIosPlist = (content, path) => {
  if (/NSAllowsArbitraryLoads/.test(content)) {
    return [`${path}: NSAllowsArbitraryLoads is not allowed, keep App Transport Security at its default`]
  }

  return []
}

const main = () => {
  const errors = []

  if (!existsSync(MANIFEST)) {
    errors.push('android/app/src/main/AndroidManifest.xml is missing')
  } else {
    errors.push(
      ...validateManifest(readFileSync(MANIFEST, 'utf8'), relative(ROOT, MANIFEST)),
    )
  }

  if (!existsSync(NETWORK_CONFIG)) {
    errors.push('android/app/src/main/res/xml/network_security_config.xml is missing')
  } else {
    errors.push(
      ...validateNetworkConfig(
        readFileSync(NETWORK_CONFIG, 'utf8'),
        relative(ROOT, NETWORK_CONFIG),
      ),
    )
  }

  errors.push(
    ...validateDartSources(
      collectDartFiles(LIB).map(path => ({
        path: relative(ROOT, path),
        content: readFileSync(path, 'utf8'),
      })),
    ),
  )

  if (existsSync(IOS_PLIST)) {
    errors.push(...validateIosPlist(readFileSync(IOS_PLIST, 'utf8'), relative(ROOT, IOS_PLIST)))
  }

  if (errors.length > 0) {
    console.error('android-network guard failed:')
    for (const error of errors) {
      console.error(`- ${error}`)
    }
    return 1
  }

  console.log('android-network guard passed.')
  return 0
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exit(main())
}
