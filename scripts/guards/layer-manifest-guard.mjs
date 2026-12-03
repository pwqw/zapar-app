#!/usr/bin/env node

import { execFileSync } from 'node:child_process'
import { existsSync, readFileSync, writeFileSync } from 'node:fs'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'

const SCRIPT_DIR = dirname(fileURLToPath(import.meta.url))
const ROOT = process.env.ZAPAR_ROOT ? resolve(process.env.ZAPAR_ROOT) : join(SCRIPT_DIR, '..', '..')
const LAYERS_FILE = join(ROOT, 'docs', 'zapar', 'layers.json')
const UPSTREAM_FILE = join(ROOT, 'docs', 'zapar', 'layers.upstream.json')
const ANCHOR_PATTERN = /^(?:base\/zapar|feat\/[A-Za-z0-9._/-]+)$/
const BASE_PATTERN = /^(?:base\/zapar|upstream\/master)$/

const git = (root, args, { allowFail = false } = {}) => {
  try {
    return execFileSync('git', ['-C', root, ...args], {
      encoding: 'utf8',
      maxBuffer: 1024 * 1024 * 64,
      stdio: ['ignore', 'pipe', 'pipe'],
    }).trim()
  } catch (error) {
    if (allowFail) {
      return null
    }
    throw error
  }
}

const anchorOf = layer => layer?.anchor ?? layer?.ref ?? null

const validateLayers = (document, label, { requireLayers = true } = {}) => {
  const errors = []

  if (!document || typeof document !== 'object' || Array.isArray(document)) {
    return [`${label} must contain a JSON object`]
  }

  if (document.schema !== 1) {
    errors.push(`${label}: schema must be 1`)
  }

  if (document.base !== undefined && !BASE_PATTERN.test(document.base)) {
    errors.push(`${label}: base must be base/zapar or upstream/master`)
  }

  if (document.excluded !== undefined) {
    if (!Array.isArray(document.excluded) || document.excluded.some(path => typeof path !== 'string')) {
      errors.push(`${label}: excluded must be an array of paths`)
    }
  }

  if (document.layers === undefined) {
    if (requireLayers) {
      errors.push(`${label}: layers must be an array`)
    }
    return errors
  }

  if (!Array.isArray(document.layers) || document.layers.length === 0) {
    errors.push(`${label}: layers must be a non-empty array`)
    return errors
  }

  const anchors = new Set()

  for (const [position, layer] of document.layers.entries()) {
    if (!layer || typeof layer !== 'object' || Array.isArray(layer)) {
      errors.push(`${label}: layer ${position} must be an object`)
      continue
    }

    if (layer.index !== position) {
      errors.push(`${label}: layer indices must be contiguous from 0; expected ${position}, found ${layer.index}`)
    }

    const anchor = anchorOf(layer)
    if (typeof anchor !== 'string' || !ANCHOR_PATTERN.test(anchor)) {
      errors.push(`${label}: layer ${position} anchor must be base/zapar or feat/*, found ${anchor}`)
    } else if (anchors.has(anchor)) {
      errors.push(`${label}: anchor ${anchor} is declared more than once`)
    } else {
      anchors.add(anchor)
    }
  }

  if (!anchors.has('base/zapar')) {
    errors.push(`${label}: layers must include the base/zapar anchor`)
  }

  return errors
}

export const computeAnchorCounts = (root, anchor, excluded = []) => {
  const excludedPaths = new Set(excluded)
  const commit = git(root, ['rev-parse', '--verify', '--quiet', anchor], { allowFail: true })
  if (!commit) {
    return null
  }

  const parent = git(root, ['rev-parse', '--verify', '--quiet', `${anchor}~1`], { allowFail: true })
  if (!parent) {
    return null
  }

  const output = git(root, ['diff', '--numstat', '--no-renames', `${anchor}~1`, anchor])
  let added = 0
  let deleted = 0
  let paths = 0

  for (const line of output.split('\n')) {
    if (!line.trim()) {
      continue
    }

    const [addedCount, deletedCount, ...rest] = line.split('\t')
    const path = rest.join('\t')
    if (excludedPaths.has(path)) {
      continue
    }

    paths += 1
    added += addedCount === '-' ? 0 : Number(addedCount)
    deleted += deletedCount === '-' ? 0 : Number(deletedCount)
  }

  return { paths, added, deleted }
}

const sortedPaths = layer => {
  const paths = Array.isArray(layer.paths) ? layer.paths : Array.isArray(layer.files) ? layer.files : null
  return paths ? [...paths].sort() : null
}

const compareCounts = (layer, label, actual, excluded = []) => {
  const errors = []

  if (!layer.counts || typeof layer.counts !== 'object' || Array.isArray(layer.counts)) {
    errors.push(`${label}: counts are missing; run with --write`)
    return errors
  }

  for (const key of ['paths', 'added', 'deleted']) {
    if (layer.counts[key] !== undefined && layer.counts[key] !== actual[key]) {
      errors.push(`${label}: counts.${key} is ${layer.counts[key]}, expected ${actual[key]}`)
    }
  }

  if (layer.counts.paths === undefined) {
    errors.push(`${label}: counts.paths is missing; run with --write`)
  }

  const declaredPaths = sortedPaths(layer)
  if (declaredPaths) {
    const excludedPaths = new Set(excluded)
    const expected = git(ROOT, ['diff', '--name-only', '--no-renames', `${layer.anchor ?? layer.ref}~1`, layer.anchor ?? layer.ref])
      .split('\n')
      .filter(Boolean)
      .filter(path => !excludedPaths.has(path))
      .sort()

    if (JSON.stringify(declaredPaths) !== JSON.stringify(expected)) {
      errors.push(`${label}: paths do not match the anchor delta; run with --write`)
    }
  }

  return errors
}

const main = () => {
  const write = process.argv.includes('--write')
  const unknown = process.argv
    .slice(2)
    .filter(argument => argument.startsWith('--') && argument !== '--write')

  if (unknown.length > 0) {
    console.error(`layer-manifest: unknown argument(s): ${unknown.join(', ')}`)
    return 1
  }

  if (!existsSync(LAYERS_FILE) && !existsSync(UPSTREAM_FILE)) {
    console.log('layer-manifest: skipped; docs/zapar/layers*.json is not present yet.')
    return 0
  }

  if (!existsSync(LAYERS_FILE) || !existsSync(UPSTREAM_FILE)) {
    console.error('layer-manifest guard failed: both docs/zapar/layers.json and layers.upstream.json are required')
    return 1
  }

  let generated
  let upstream
  try {
    generated = JSON.parse(readFileSync(LAYERS_FILE, 'utf8'))
  } catch (error) {
    console.error(`layer-manifest guard failed: layers.json is not valid JSON: ${error.message}`)
    return 1
  }

  try {
    upstream = JSON.parse(readFileSync(UPSTREAM_FILE, 'utf8'))
  } catch (error) {
    console.error(`layer-manifest guard failed: layers.upstream.json is not valid JSON: ${error.message}`)
    return 1
  }

  const errors = [
    ...validateLayers(generated, 'layers.json'),
    ...validateLayers(upstream, 'layers.upstream.json', { requireLayers: false }),
  ]

  if (upstream.seams !== undefined) {
    if (!upstream.seams || typeof upstream.seams !== 'object' || Array.isArray(upstream.seams)) {
      errors.push('layers.upstream.json: seams must be an object')
    } else {
      for (const [id, paths] of Object.entries(upstream.seams)) {
        if (!Array.isArray(paths) || paths.length === 0) {
          errors.push(`layers.upstream.json: seam ${id} must list at least one path`)
          continue
        }
        for (const path of paths) {
          if (typeof path !== 'string' || !path.trim()) {
            errors.push(`layers.upstream.json: seam ${id} has an empty path`)
          }
        }
      }
    }
  }

  if (errors.length > 0) {
    console.error('layer-manifest guard failed:')
    for (const error of errors) {
      console.error(`- ${error}`)
    }
    return 1
  }

  const anchors = generated.layers.map(anchorOf)
  const excluded = Array.isArray(generated.excluded)
    ? generated.excluded.filter(path => typeof path === 'string')
    : []
  const counts = new Map()
  const missing = []

  for (const anchor of anchors) {
    const actual = computeAnchorCounts(ROOT, anchor, excluded)
    if (actual === null) {
      missing.push(anchor)
    } else {
      counts.set(anchor, actual)
    }
  }

  if (missing.length > 0) {
    console.log(
      `layer-manifest: skipped delta checks; anchors are not available locally (shallow clone?): ${missing.join(', ')}`,
    )
    return 0
  }

  if (write) {
    for (const layer of generated.layers) {
      layer.counts = { ...(layer.counts ?? {}), ...counts.get(anchorOf(layer)) }
    }
    writeFileSync(LAYERS_FILE, `${JSON.stringify(generated, null, 2)}\n`)
    console.log(`layer-manifest: wrote counts for ${generated.layers.length} layer(s).`)
    return 0
  }

  const countErrors = []
  for (const layer of generated.layers) {
    const anchor = anchorOf(layer)
    countErrors.push(...compareCounts(layer, `layers.json (${anchor})`, counts.get(anchor), excluded))
  }

  if (countErrors.length > 0) {
    console.error('layer-manifest guard failed:')
    for (const error of countErrors) {
      console.error(`- ${error}`)
    }
    return 1
  }

  console.log(`layer-manifest guard passed (${generated.layers.length} layer(s)).`)
  return 0
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exit(main())
}
