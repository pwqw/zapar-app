#!/usr/bin/env node

import { existsSync, readFileSync, readdirSync, statSync } from 'node:fs'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'

const SCRIPT_DIR = dirname(fileURLToPath(import.meta.url))
const ROOT = process.env.ZAPAR_ROOT ? resolve(process.env.ZAPAR_ROOT) : join(SCRIPT_DIR, '..', '..')
const AGENTS_FILE = join(ROOT, 'AGENTS.md')
const DOCS_ZAPAR = join(ROOT, 'docs', 'zapar')

export const parseFrontmatter = content => {
  const normalized = content.replace(/^\uFEFF/, '').replace(/\r\n/g, '\n')
  const match = normalized.match(/^---\n([\s\S]*?)\n---(?:\n|$)/)

  if (!match) {
    return null
  }

  const frontmatter = {}
  for (const line of match[1].split('\n')) {
    const entry = line.match(/^([A-Za-z][\w-]*):\s*(.*)$/)
    if (entry) {
      frontmatter[entry[1]] = entry[2].trim().replace(/^['"]|['"]$/g, '')
    }
  }

  return frontmatter
}

export const validateDoc = (content, filePath, { required = true } = {}) => {
  const errors = []
  const frontmatter = parseFrontmatter(content)

  if (!frontmatter) {
    if (required) {
      errors.push(`${filePath}: missing YAML frontmatter`)
    }
    return errors
  }

  if (!frontmatter.description) {
    errors.push(`${filePath}: frontmatter is missing a non-empty description`)
  }

  return errors
}

const stripCode = content =>
  content
    .replace(/```[\s\S]*?```/g, '')
    .replace(/`[^`\n]*`/g, '')

export const findRelativeLinks = content => {
  const links = new Set()
  const pattern = /!?\[[^\]]*\]\(\s*<?([^)\s>]+)>?(?:\s+["'][^"']*["'])?\s*\)/g

  for (const match of stripCode(content).matchAll(pattern)) {
    const target = match[1]

    if (/^(?:[a-z][a-z0-9+.-]*:|\/\/|#)/i.test(target)) {
      continue
    }

    links.add(target)
  }

  return links
}

export const checkRelativeLinks = (filePath, content, rootDir = ROOT) => {
  const errors = []

  for (const rawTarget of findRelativeLinks(content)) {
    const withoutFragment = rawTarget.split('#')[0].split('?')[0]

    if (!withoutFragment) {
      continue
    }

    let target
    try {
      target = decodeURIComponent(withoutFragment)
    } catch {
      target = withoutFragment
    }

    const absolute = target.startsWith('/')
      ? resolve(rootDir, `.${target}`)
      : resolve(dirname(filePath), target)

    if (!existsSync(absolute)) {
      errors.push(`${filePath}: relative link does not resolve: ${rawTarget}`)
    }
  }

  return errors
}

export const findDocReferences = content => {
  const references = new Set()
  const pattern = /docs\/zapar\/[A-Za-z0-9_./-]*/g

  for (const match of stripCode(content).matchAll(pattern)) {
    references.add(match[0].replace(/[.,;:]+$/, ''))
  }

  return references
}

export const checkDocReferences = (content, rootDir = ROOT) => {
  const errors = []

  for (const reference of findDocReferences(content)) {
    if (!existsSync(join(rootDir, reference))) {
      errors.push(`AGENTS.md references a missing path: ${reference}`)
    }
  }

  return errors
}

export const collectMarkdownFiles = directory => {
  if (!existsSync(directory)) {
    return []
  }

  const files = []
  for (const entry of readdirSync(directory, { withFileTypes: true })) {
    const fullPath = join(directory, entry.name)

    if (entry.isDirectory()) {
      files.push(...collectMarkdownFiles(fullPath))
    } else if (entry.isFile() && entry.name.endsWith('.md')) {
      files.push(fullPath)
    }
  }

  return files.sort()
}

const main = () => {
  const errors = []

  if (!existsSync(DOCS_ZAPAR)) {
    console.log('agentic-docs: skipped; docs/zapar/ is not present yet.')
    return 0
  }

  for (const filePath of collectMarkdownFiles(DOCS_ZAPAR)) {
    const content = readFileSync(filePath, 'utf8')
    const label = filePath.slice(ROOT.length + 1)
    errors.push(...validateDoc(content, label))
    errors.push(...checkRelativeLinks(filePath, content))
  }

  if (existsSync(AGENTS_FILE)) {
    const content = readFileSync(AGENTS_FILE, 'utf8')
    const frontmatter = parseFrontmatter(content)

    if (frontmatter && !frontmatter.description) {
      errors.push('AGENTS.md: frontmatter is missing a non-empty description')
    }

    errors.push(...checkRelativeLinks(AGENTS_FILE, content))
    errors.push(...checkDocReferences(content))
  }

  if (errors.length > 0) {
    console.error('agentic-docs guard failed:')
    for (const error of errors) {
      console.error(`- ${error}`)
    }
    return 1
  }

  console.log('agentic-docs guard passed.')
  return 0
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exit(main())
}
