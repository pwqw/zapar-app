import assert from 'node:assert/strict'
import { spawnSync } from 'node:child_process'
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join, resolve } from 'node:path'
import test from 'node:test'

const script = resolve('scripts/guards/android-network-guard.mjs')

const manifest = ({ cleartext = false, reference = true } = {}) =>
  [
    '<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="ar.zap.app">',
    '    <application',
    '        android:label="Zapar"',
    `${reference ? '        android:networkSecurityConfig="@xml/network_security_config"' : ''}`,
    `${cleartext ? '        android:usesCleartextTraffic="true"' : ''}`,
    '        android:enableOnBackInvokedCallback="true" />',
    '</manifest>',
    '',
  ]
    .filter(line => line !== '')
    .join('\n')

const networkConfig = ({
  baseCleartext = 'true',
  certificates = true,
  denyHost = 'zap.ar',
} = {}) =>
  [
    '<?xml version="1.0" encoding="utf-8"?>',
    '<network-security-config>',
    `    <base-config cleartextTrafficPermitted="${baseCleartext}">`,
    '        <trust-anchors>',
    `${certificates ? '            <certificates src="system" />' : ''}`,
    '        </trust-anchors>',
    '    </base-config>',
    '    <domain-config cleartextTrafficPermitted="false">',
    `        <domain includeSubdomains="true">${denyHost}</domain>`,
    '    </domain-config>',
    '</network-security-config>',
    '',
  ]
    .filter(line => line !== '')
    .join('\n')

const createRoot = ({
  manifestOptions,
  configOptions,
  dartSource,
  plist,
} = {}) => {
  const root = mkdtempSync(join(tmpdir(), 'zapar-android-network-'))
  mkdirSync(join(root, 'android', 'app', 'src', 'main', 'res', 'xml'), { recursive: true })
  mkdirSync(join(root, 'ios', 'Runner'), { recursive: true })
  mkdirSync(join(root, 'lib'), { recursive: true })

  writeFileSync(join(root, 'android', 'app', 'src', 'main', 'AndroidManifest.xml'), manifest(manifestOptions))
  writeFileSync(
    join(root, 'android', 'app', 'src', 'main', 'res', 'xml', 'network_security_config.xml'),
    networkConfig(configOptions),
  )
  writeFileSync(join(root, 'lib', 'main.dart'), dartSource ?? 'void main() {}\n')
  writeFileSync(
    join(root, 'ios', 'Runner', 'Info.plist'),
    plist ?? '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict></dict></plist>\n',
  )

  return root
}

const run = root => spawnSync(process.execPath, [script], {
  encoding: 'utf8',
  env: { ...process.env, ZAPAR_ROOT: root },
})

const withRoot = (options, assertions) => {
  const root = createRoot(options)
  try {
    assertions(root)
  } finally {
    rmSync(root, { recursive: true, force: true })
  }
}

test('passes on a clean repository', () => {
  withRoot({}, root => {
    const result = run(root)
    assert.equal(result.status, 0, result.stderr)
    assert.match(result.stdout, /passed/)
  })
})

test('fails when the manifest still sets usesCleartextTraffic', () => {
  withRoot({ manifestOptions: { cleartext: true } }, root => {
    const result = run(root)
    assert.equal(result.status, 1)
    assert.match(result.stderr, /AndroidManifest\.xml: usesCleartextTraffic/)
  })
})

test('fails when the manifest lacks the network security config reference', () => {
  withRoot({ manifestOptions: { reference: false } }, root => {
    const result = run(root)
    assert.equal(result.status, 1)
    assert.match(result.stderr, /missing android:networkSecurityConfig="@xml\/network_security_config"/)
  })
})

test('fails when the network security config is missing', () => {
  withRoot({}, root => {
    rmSync(join(root, 'android', 'app', 'src', 'main', 'res', 'xml', 'network_security_config.xml'))
    const result = run(root)
    assert.equal(result.status, 1)
    assert.match(result.stderr, /network_security_config\.xml is missing/)
  })
})

test('fails when the base config does not permit cleartext traffic', () => {
  withRoot({ configOptions: { baseCleartext: 'false' } }, root => {
    const result = run(root)
    assert.equal(result.status, 1)
    assert.match(result.stderr, /<base-config> must permit cleartext traffic/)
  })
})

test('fails when zap.ar is not denied cleartext', () => {
  withRoot({ configOptions: { denyHost: 'example.com' } }, root => {
    const result = run(root)
    assert.equal(result.status, 1)
    assert.match(result.stderr, /missing a <domain-config cleartextTrafficPermitted="false"> for zap\.ar/)
  })
})

test('fails when the base config does not trust system certificates', () => {
  withRoot({ configOptions: { certificates: false } }, root => {
    const result = run(root)
    assert.equal(result.status, 1)
    assert.match(result.stderr, /<base-config> must trust the system certificates/)
  })
})

test('fails when Dart sources use badCertificateCallback', () => {
  withRoot(
    { dartSource: 'void main() { client.badCertificateCallback = (cert, host, port) => true; }\n' },
    root => {
      const result = run(root)
      assert.equal(result.status, 1)
      assert.match(result.stderr, /lib\/main\.dart: badCertificateCallback is not allowed/)
    },
  )
})

test('fails when iOS allows arbitrary loads', () => {
  withRoot(
    {
      plist:
        '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict><key>NSAppTransportSecurity</key><dict><key>NSAllowsArbitraryLoads</key><true/></dict></dict></plist>\n',
    },
    root => {
      const result = run(root)
      assert.equal(result.status, 1)
      assert.match(result.stderr, /Info\.plist: NSAllowsArbitraryLoads is not allowed/)
    },
  )
})
