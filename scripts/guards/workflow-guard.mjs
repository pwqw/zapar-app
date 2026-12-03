#!/usr/bin/env node

import { existsSync, readFileSync } from 'node:fs'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'

const SCRIPT_DIR = dirname(fileURLToPath(import.meta.url))
const ROOT = process.env.ZAPAR_ROOT ? resolve(process.env.ZAPAR_ROOT) : join(SCRIPT_DIR, '..', '..')
const WORKFLOWS = join(ROOT, '.github', 'workflows')
const PIPELINE = join(WORKFLOWS, 'pipeline.yml')
const RELEASE = join(WORKFLOWS, 'release.yml')
const SCREENSHOTS = join(WORKFLOWS, 'screenshots.yml')

export const parseOnBlock = content => {
  const lines = content.split('\n')
  const start = lines.findIndex(line => /^(?:"on"|'on'|on):\s*$/.test(line))

  if (start === -1) {
    return null
  }

  const block = [lines[start]]
  for (const line of lines.slice(start + 1)) {
    if (/^[A-Za-z0-9_"']+:\s*/.test(line)) {
      break
    }
    block.push(line)
  }

  return block.join('\n')
}

export const jobNames = content => {
  const lines = content.split('\n')
  const start = lines.findIndex(line => /^jobs:\s*$/.test(line))

  if (start === -1) {
    return []
  }

  return lines
    .slice(start + 1)
    .map(line => line.match(/^ {2}([A-Za-z0-9_-]+):\s*$/))
    .filter(Boolean)
    .map(match => match[1])
}

export const validateWorkflowSet = ({ pipeline, release, screenshots }) => {
  const errors = []
  const onBlock = parseOnBlock(release)

  if (!onBlock) {
    errors.push('release.yml: missing on: block')
  } else {
    if (!/workflow_dispatch\s*:/.test(onBlock)) {
      errors.push('release.yml: workflow_dispatch trigger is required')
    }

    if (/pull_request\s*:/.test(onBlock)) {
      errors.push('release.yml: pull_request must not trigger a release')
    }

    if (!/tags\s*:/.test(onBlock) || !/zapar_v\*/.test(onBlock)) {
      errors.push('release.yml: push trigger must be limited to zapar_v* tags')
    }

    const pushBlock = onBlock.split(/^\s{2}push:\s*$/m)[1]?.split(/^\s{2}\S/m)[0] ?? ''
    if (/branches\s*:/.test(pushBlock) && /\bmain\b/.test(pushBlock)) {
      errors.push('release.yml: push to main must never trigger a release')
    }
  }

  if (/PACKAGE_NAME|APP_LABEL/.test(release)) {
    errors.push('release.yml: PACKAGE_NAME and APP_LABEL are not part of the release contract')
  }

  const pipelineOn = parseOnBlock(pipeline)
  if (!pipelineOn || !/pull_request\s*:/.test(pipelineOn)) {
    errors.push('pipeline.yml: pull_request trigger is required')
  }
  if (!pipelineOn || !/push\s*:/.test(pipelineOn) || !/main/.test(pipelineOn)) {
    errors.push('pipeline.yml: push to main trigger is required')
  }

  const jobs = jobNames(pipeline)
  for (const required of ['format', 'analyze', 'test', 'build-web']) {
    if (!jobs.includes(required)) {
      errors.push(`pipeline.yml: missing ${required} job`)
    }
  }

  for (const formFactor of ['phone', 'tablet7', 'tablet10']) {
    if (!new RegExp(`form_factor:\\s*${formFactor}\\b`).test(screenshots)) {
      errors.push(`screenshots.yml: matrix is missing ${formFactor}`)
    }
  }

  if (!/api-level:\s*34\b/.test(screenshots) || !/arch:\s*x86_64\b/.test(screenshots)) {
    errors.push('screenshots.yml: emulator must use API 34 x86_64')
  }

  return errors
}

const main = () => {
  const errors = []

  for (const [label, path] of [
    ['pipeline.yml', PIPELINE],
    ['release.yml', RELEASE],
    ['screenshots.yml', SCREENSHOTS],
  ]) {
    if (!existsSync(path)) {
      errors.push(`.github/workflows/${label} is missing`)
    }
  }

  if (errors.length === 0) {
    errors.push(
      ...validateWorkflowSet({
        pipeline: readFileSync(PIPELINE, 'utf8'),
        release: readFileSync(RELEASE, 'utf8'),
        screenshots: readFileSync(SCREENSHOTS, 'utf8'),
      }),
    )
  }

  if (errors.length > 0) {
    console.error('workflow guard failed:')
    for (const error of errors) {
      console.error(`- ${error}`)
    }
    return 1
  }

  console.log('workflow guard passed.')
  return 0
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exit(main())
}
