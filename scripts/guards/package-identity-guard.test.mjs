import assert from 'node:assert/strict'
import { execFileSync, spawnSync } from 'node:child_process'
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join, resolve } from 'node:path'
import test from 'node:test'
import {
  findForbiddenTracked,
  isForbiddenPath,
  missingIgnorePatterns,
  parseBundleIdentifiers,
  validateAndroidIdentity,
  validateIosBundleIds,
} from './package-identity-guard.mjs'

const script = resolve('scripts/guards/package-identity-guard.mjs')

const git = (cwd, ...args) => execFileSync('git', args, { cwd, encoding: 'utf8' })

const createRoot = ({ ignoreEnv = true } = {}) => {
  const root = mkdtempSync(join(tmpdir(), 'zapar-identity-'))
  mkdirSync(join(root, 'android', 'app'), { recursive: true })
  mkdirSync(join(root, 'ios', 'Runner.xcodeproj'), { recursive: true })

  writeFileSync(
    join(root, 'android', 'app', 'build.gradle'),
    'android {\n  namespace "ar.zap.app"\n  defaultConfig { applicationId "ar.zap.app" }\n}\n',
  )
  writeFileSync(
    join(root, 'ios', 'Runner.xcodeproj', 'project.pbxproj'),
    'PRODUCT_BUNDLE_IDENTIFIER = ar.zap.app;\nPRODUCT_BUNDLE_IDENTIFIER = "ar.zap.app";\n',
  )
  writeFileSync(
    join(root, '.gitignore'),
    ['*.jks', '*.keystore', 'key.properties', ignoreEnv ? '.env' : '', 'local.properties', ''].join('\n'),
  )

  git(root, 'init', '-b', 'main')
  git(root, 'config', 'user.email', 'test@example.com')
  git(root, 'config', 'user.name', 'Test')
  return root
}

const run = root => spawnSync(process.execPath, [script], {
  encoding: 'utf8',
  env: { ...process.env, ZAPAR_ROOT: root },
})

test('accepts ar.zap.app in Gradle and Xcode', () => {
  assert.deepEqual(
    validateAndroidIdentity([
      {
        path: 'android/app/build.gradle',
        content: 'namespace "ar.zap.app"\napplicationId = "ar.zap.app"\n',
      },
    ]),
    [],
  )
  assert.deepEqual(
    validateIosBundleIds([
      { path: 'ios/Runner.xcodeproj/project.pbxproj', content: 'PRODUCT_BUNDLE_IDENTIFIER = ar.zap.app;' },
    ]),
    [],
  )
})

test('rejects a different applicationId or namespace', () => {
  const errors = validateAndroidIdentity([
    {
      path: 'android/app/build.gradle',
      content: 'namespace "phanan.koel.app"\napplicationId "ar.zap.app"\n',
    },
  ])

  assert.match(errors[0], /namespace must be ar\.zap\.app/)
})

test('rejects a different iOS bundle identifier', () => {
  const errors = validateIosBundleIds([
    { path: 'ios/project.pbxproj', content: 'PRODUCT_BUNDLE_IDENTIFIER = dev.koel.koel;' },
  ])

  assert.match(errors[0], /must be ar\.zap\.app/)
})

test('parses quoted and unquoted bundle identifiers', () => {
  assert.deepEqual(
    parseBundleIdentifiers('PRODUCT_BUNDLE_IDENTIFIER = ar.zap.app;\nPRODUCT_BUNDLE_IDENTIFIER = "ar.zap.app";'),
    ['ar.zap.app', 'ar.zap.app'],
  )
})

test('classifies secret material paths', () => {
  assert.ok(isForbiddenPath('android/app/upload-keystore.jks'))
  assert.ok(isForbiddenPath('android/release.keystore'))
  assert.ok(isForbiddenPath('android/key.properties'))
  assert.ok(isForbiddenPath('.env'))
  assert.ok(isForbiddenPath('android/local.properties'))
  assert.ok(!isForbiddenPath('.env.example'))
  assert.ok(!isForbiddenPath('lib/main.dart'))
  assert.deepEqual(findForbiddenTracked(['.env', 'lib/main.dart']), ['.env'])
})

test('detects every missing gitignore rule', () => {
  const root = createRoot({ ignoreEnv: false })
  try {
    const missing = missingIgnorePatterns(root)
    assert.deepEqual(missing, ['.env'])
  } finally {
    rmSync(root, { recursive: true, force: true })
  }
})

test('passes on a clean repository', () => {
  const root = createRoot()
  try {
    const result = run(root)
    assert.equal(result.status, 0, result.stderr)
    assert.match(result.stdout, /passed/)
  } finally {
    rmSync(root, { recursive: true, force: true })
  }
})

test('fails on the wrong Android identity', () => {
  const root = createRoot()
  try {
    writeFileSync(
      join(root, 'android', 'app', 'build.gradle'),
      'namespace "ar.zap.app"\napplicationId "com.example.app"\n',
    )
    const result = run(root)
    assert.equal(result.status, 1)
    assert.match(result.stderr, /applicationId must be ar\.zap\.app/)
  } finally {
    rmSync(root, { recursive: true, force: true })
  }
})

test('fails when secret material is tracked', () => {
  const root = createRoot()
  try {
    writeFileSync(join(root, 'android', 'app', 'upload-keystore.jks'), 'secret')
    git(root, 'add', '-f', 'android/app/upload-keystore.jks')
    const result = run(root)
    assert.equal(result.status, 1)
    assert.match(result.stderr, /forbidden secret material is committed/)
  } finally {
    rmSync(root, { recursive: true, force: true })
  }
})

test('fails when .env is not ignored', () => {
  const root = createRoot({ ignoreEnv: false })
  try {
    const result = run(root)
    assert.equal(result.status, 1)
    assert.match(result.stderr, /\.gitignore does not ignore \.env/)
  } finally {
    rmSync(root, { recursive: true, force: true })
  }
})
