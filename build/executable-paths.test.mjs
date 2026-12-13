import assert from 'node:assert/strict'
import { execFileSync, spawn, spawnSync } from 'node:child_process'
import { once } from 'node:events'
import { constants } from 'node:fs'
import { access, chmod, mkdir, mkdtemp, readFile, realpath, rm, writeFile } from 'node:fs/promises'
import net from 'node:net'
import os from 'node:os'
import path from 'node:path'
import { setTimeout as delay } from 'node:timers/promises'
import test from 'node:test'
import { stripVTControlCharacters } from 'node:util'

assert.equal(process.argv.length, 4, 'pass the built server and CLI paths')
const [serverExecutable, cliExecutable] = process.argv.slice(2).map((value) => path.resolve(value))

async function findTool(name) {
  for (const directory of process.env.PATH.split(path.delimiter)) {
    const candidate = path.resolve(directory, name)
    try {
      await access(candidate, constants.X_OK)
      return candidate
    } catch { /* Try the next PATH entry. */ }
  }
  throw new Error(name + ' must be on PATH for executable integration tests')
}

const git = await findTool('git')
const rg = await findTool('rg')
const quote = (value) => "'" + value.replaceAll("'", "'\\''") + "'"

async function fixture(t) {
  const root = await mkdtemp(path.join(os.tmpdir(), 'rvw-executables-'))
  t.after(() => rm(root, { recursive: true, force: true }))
  const home = path.join(root, 'home')
  const repository = path.join(root, 'repository')
  const configPath = path.join(home, '.config/rvw/config.json')
  const bin = path.join(repository, '.git/tools with spaces')
  await mkdir(path.dirname(configPath), { recursive: true })
  await mkdir(repository)
  const env = {
    ...process.env,
    HOME: home,
    GIT_CONFIG_NOSYSTEM: '1',
    GIT_CONFIG_GLOBAL: path.join(home, 'no-global-config'),
  }
  const runGit = (...args) => execFileSync(git, [
    '-C', repository, '-c', 'core.hooksPath=/dev/null',
    '-c', 'user.name=rvw tests', '-c', 'user.email=rvw-tests@example.invalid',
    '-c', 'commit.gpgSign=false', ...args,
  ], { env, encoding: 'utf8' }).trim()
  runGit('init', '--quiet')
  await writeFile(path.join(repository, '.gitignore'), 'ignored.txt\n')
  await writeFile(path.join(repository, 'tracked.txt'), 'base needle\n')
  runGit('add', '.')
  runGit('commit', '--quiet', '-m', 'base')
  await writeFile(path.join(repository, 'tracked.txt'), 'head needle\n')
  runGit('commit', '--quiet', '-am', 'head')
  runGit('remote', 'add', 'origin', 'https://github.com/owner/repository.git')
  await writeFile(path.join(repository, 'ignored.txt'), 'ignored needle\n')
  await mkdir(bin)
  const tool = async (name, body) => {
    const executable = path.join(bin, name)
    await writeFile(executable, '#!/bin/sh\nprintf \'%s\\n\' "$*" >> ' + quote(executable + '.calls') + '\n' + body + '\n')
    await chmod(executable, 0o755)
    return executable
  }
  const executables = {
    git: await tool('custom git', 'exec ' + quote(git) + ' "$@"'),
    gh: await tool('custom gh', "printf '[]'"),
    rg: await tool('custom rg', 'exec ' + quote(rg) + ' "$@"'),
  }
  const configure = (configuration) => writeFile(configPath, JSON.stringify(configuration))
  await configure({ executables })
  return { repository, bin, env, executables, configure }
}

async function unusedPort() {
  const socket = net.createServer()
  socket.listen(0, '127.0.0.1')
  await once(socket, 'listening')
  const { port } = socket.address()
  await new Promise((resolve, reject) => socket.close((error) => error ? reject(error) : resolve()))
  return port
}

async function startServer(t, fixture, env = fixture.env, directory = fixture.repository) {
  const port = await unusedPort()
  const child = spawn(serverExecutable, [
    'serve', '--directory', directory, '--port', String(port),
  ], { env, stdio: ['ignore', 'ignore', 'pipe'] })
  let output = ''
  child.stderr.on('data', (chunk) => { output += chunk })
  const exited = once(child, 'exit')
  t.after(async () => {
    if (child.exitCode === null && child.signalCode === null) child.kill('SIGKILL')
    await exited
  })
  let sessionId
  const request = async (route, body) => {
    const response = await fetch('http://127.0.0.1:' + port + '/api/' + route, {
      ...(body ? { method: 'POST', body: JSON.stringify(body) } : {}),
      headers: { ...(body ? { 'Content-Type': 'application/json' } : {}), ...(sessionId ? { 'X-Rvw-Session': String(sessionId) } : {}) },
      signal: AbortSignal.timeout(2000),
    })
    const result = await response.json()
    // The next test request acts as the document loaded after a successful reset.
    if (route === 'review/reload' && response.ok) sessionId = result.sessionId
    return { status: response.status, body: result }
  }
  const deadline = Date.now() + 5000
  while (Date.now() < deadline) {
    assert.equal(child.exitCode, null, 'server failed at startup: ' + output)
    try {
      await request('configuration')
      return request
    } catch {
      await delay(25)
    }
  }
  assert.fail('server did not become ready: ' + output)
}

function runFailure(executable, args, env, cwd) {
  try {
    execFileSync(executable, args, { env, cwd, encoding: 'utf8', timeout: 5000, stdio: ['ignore', 'pipe', 'pipe'] })
    assert.fail('the operation must fail')
  } catch (error) {
    assert.ok(error.status > 0, 'expected an exit failure, received ' + error)
    return error.stderr
  }
}

test('CLI interactive errors return status 2 before configuration or GUI launch', () => {
  const env = { ...process.env, HOME: '/rvw-no-home', PATH: '/rvw-no-tools' }
  for (const flag of ['-i', '--interactive']) {
    for (const source of [['-r', 'a..b'], ['--range', 'a..b'], ['-l'], ['--last-commit']]) {
      for (const args of [[flag, ...source], [...source, flag]]) {
        const result = spawnSync(cliExecutable, args, { env, encoding: 'utf8', timeout: 5000 })
        assert.equal(result.status, 2, JSON.stringify(args))
        assert.match(result.stderr, /use only one of --interactive, --range, and --last-commit/)
        assert.doesNotMatch(result.stderr, /unable to launch|unable to load user configuration/)
      }
    }
  }
})

test('CLI help, version, and usage errors require no worktree', async (t) => {
  const cwd = await mkdtemp(path.join(os.tmpdir(), 'rvw-usage-'))
  t.after(() => rm(cwd, { recursive: true, force: true }))
  const env = { ...process.env, HOME: '/rvw-no-home', PATH: '/rvw-no-tools' }
  const run = (...args) => spawnSync(cliExecutable, args, { cwd, env, encoding: 'utf8', timeout: 5000 })
  for (const flag of ['-h', '--help']) {
    const root = run(flag)
    assert.equal(root.status, 0)
    assert.match(stripVTControlCharacters(root.stdout), /Available commands:\n\s+pr\s/)
    assert.match(root.stdout, /-i, --interactive/)
    assert.match(root.stdout, /github\.com\/OWNER\/REPO\/compare\/BASE\.\.\.HEAD/)
    assert.equal(root.stderr, '')
    const pr = run('pr', flag)
    assert.equal(pr.status, 0)
    assert.match(pr.stdout, /Usage: rvw pr TARGET/)
    assert.match(pr.stdout, /Pull request number or URL\./)
    assert.match(pr.stdout, /--directory/)
    assert.match(pr.stdout, /--log-level/)
    assert.doesNotMatch(pr.stdout, /--interactive|--range|--last-commit/)
    assert.equal(pr.stderr, '')
  }
  for (const flag of ['-v', '--version']) {
    const result = run(flag)
    assert.equal(result.status, 0)
    assert.match(result.stdout, /^rvw \S+\n$/)
    assert.equal(result.stderr, '')
  }
  for (const flag of ['-r', '--range']) {
    const result = run(flag, 'https://github.com/owner/repo/compare/v1...v2', '--directory', 'missing')
    assert.equal(result.status, 2)
    assert.match(result.stderr, /repository path does not exist/)
  }
  for (const [args, message] of [
    [['pr'], /Missing 1 positional argument.*Expected: TARGET.*rvw pr --help/s],
    ...[
      '', '0', '-1', 'abc', '4294967296',
      'https://example.com/owner/repo/pull/42',
      'https://github.com/owner/repo/issues/42',
      'https://github.com/owner/repo/pull/4294967296/changes',
    ].map((value) => [['pr', value], /expected a positive PR number or an HTTPS GitHub pull request URL/]),
    [['--pr', '42'], /Unknown flag: --pr/],
    [['./repo'], /Unknown command: '\.\/repo'/],
    [['pr', '42', './repo'], /Too many positional arguments/],
    [['--interactive', 'pr', '42'], /with the root command/],
    [['pr', '42', '--interactive'], /Unknown flag: --interactive/],
    [['--range', ''], /commit range cannot be empty/],
    ...[
      'https://example.com/owner/repo/compare/a...b',
      'https://github.com/owner/repo/pull/42',
      'https://github.com/owner/repo/compare/a...',
      'https://github.com/owner/repo/compare/a...b%zz',
    ].map((value, index) => [
      [index % 2 === 0 ? '-r' : '--range', value, '--directory', 'missing'],
      /^error: expected an HTTPS GitHub compare URL with base and head revisions/m,
    ]),
    [['--range', 'a..b', '--last-commit'], /use only one of/],
    [['--log-level', 'bogus', 'pr', '42'], /log level/],
    [['pr', '42', '--log-level', 'bogus'], /log level/],
  ]) {
    const result = run(...args)
    assert.equal(result.status, 2, JSON.stringify(args))
    assert.equal(result.stdout, '')
    assert.match(result.stderr, message)
    assert.doesNotMatch(result.stderr, /unable to launch|unable to load user configuration|outside a Git worktree/)
  }
})

test('configured paths with spaces support HTTP startup, runtime operations, and failures without fallback', async (t) => {
  const f = await fixture(t)
  const input = path.join(f.repository, 'nested', 'input')
  await mkdir(input, { recursive: true })
  const request = await startServer(t, f, { ...f.env, PATH: f.bin }, input)
  const configuration = await request('configuration')
  assert.equal(configuration.body.diagnostic, null)
  assert.deepEqual(configuration.body.configuration.executables, f.executables)
  assert.equal((await request('repository/commits')).body.commits.length, 2)
  await writeFile(path.join(f.repository, 'tracked.txt'), 'working needle\n')
  assert.equal((await request('repository/working-tree-changes')).body.files.length, 1)
  assert.deepEqual((await request('repository/pull-requests')).body.pullRequests, [])
  for (const mode of ['ignore-aware', 'all-files']) {
    const search = await request('search/text', { type: 'search_text', mode, query: 'needle' })
    assert.equal(search.status, 200)
    assert.ok(search.body.matches.some((match) => match.path === 'tracked.txt'))
    assert.equal(search.body.matches.some((match) => match.path === 'ignored.txt'), mode === 'all-files')
  }
  await rm(input, { recursive: true })
  assert.equal((await request('review/reload', { type: 'reload_review' })).status, 200)
  const overview = (await request('diffs/active')).body
  const diff = await request('diffs/' + encodeURIComponent(overview.id) + '/files?path=tracked.txt')
  assert.equal(diff.body.content.newFile.contents, 'working needle\n')
  assert.ok(!(await request('files/not-ignored')).body.includes('ignored.txt'))
  for (const executable of Object.values(f.executables)) {
    assert.ok((await readFile(executable + '.calls', 'utf8')).length > 0)
  }
  // Make working defaults available after startup. A runtime failure must not
  // switch to them when a configured executable stops working.
  for (const [name, body] of [
    ['git', 'exec ' + quote(git) + ' "$@"'],
    ['gh', "printf '[]'"],
    ['rg', 'exec ' + quote(rg) + ' "$@"'],
  ]) {
    await writeFile(path.join(f.bin, name), '#!/bin/sh\n' + body + '\n', { mode: 0o755 })
  }
  await writeFile(f.executables.gh, '#!/bin/sh\nexit 7\n')
  assert.equal((await request('repository/pull-requests')).body.error.code, 'pull_request_list_failed')
  await rm(f.executables.gh)
  const prs = await request('repository/pull-requests')
  assert.equal(prs.body.error.code, 'pull_request_list_unavailable')
  assert.match(prs.body.error.message, /executables\.gh/)
  await writeFile(f.executables.rg, '#!/bin/sh\nexit 7\n')
  assert.equal((await request('search/text', { type: 'search_text', mode: 'ignore-aware', query: 'needle' })).body.error.code, 'search_failed')
  await rm(f.executables.rg)
  for (const mode of ['ignore-aware', 'all-files']) {
    const search = await request('search/text', { type: 'search_text', mode, query: 'needle' })
    assert.equal(search.body.error.code, 'search_unavailable')
    assert.match(search.body.error.message, /executables\.rg/)
  }
  await writeFile(f.executables.git, '#!/bin/sh\nexit 7\n')
  assert.equal((await request('repository/commits')).body.error.code, 'repository_failed')
  await rm(f.executables.git)
  const commits = await request('repository/commits')
  assert.equal(commits.body.error.code, 'repository_unavailable')
  assert.match(commits.body.error.message, /executables\.git/)
  assert.equal((await request('review/reload', { type: 'reload_review' })).body.error.code, 'reload_unavailable')
  assert.deepEqual((await request('diffs/active')).body, overview)
})

test('omitted tools use process PATH independently and invalid settings retain configuration diagnostics', async (t) => {
  const f = await fixture(t)
  await writeFile(path.join(f.bin, 'gh'), "#!/bin/sh\nprintf '[]'\n", { mode: 0o755 })
  const env = { ...f.env, PATH: f.bin + path.delimiter + f.env.PATH }
  for (const configuration of [{}, { executables: {} }, { executables: { git: f.executables.git } }, { executables: { git: 'relative/git' } }]) {
    await t.test(JSON.stringify(configuration), async (t) => {
      await f.configure(configuration)
      const request = await startServer(t, f, env)
      const snapshot = (await request('configuration')).body
      if (configuration.executables?.git === 'relative/git') {
        assert.equal(snapshot.diagnostic.code, 'invalid_schema')
        assert.match(snapshot.diagnostic.message, /executables/)
        assert.deepEqual(snapshot.configuration, {})
      } else {
        assert.equal(snapshot.diagnostic, null)
      }
      assert.equal((await request('repository/commits')).status, 200)
      assert.equal((await request('repository/pull-requests')).status, 200)
      assert.equal((await request('search/text', { type: 'search_text', mode: 'ignore-aware', query: 'needle' })).status, 200)
    })
  }
})

test('startup reports missing and non-executable configured Git without using PATH Git', async (t) => {
  const f = await fixture(t)
  for (const executable of [path.join(f.bin, 'missing git'), f.executables.git]) {
    if (executable === f.executables.git) await chmod(executable, 0o644)
    await f.configure({ executables: { git: executable } })
    for (const [binary, args] of [
      [serverExecutable, ['serve', '--directory', f.repository]],
      [cliExecutable, ['--directory', f.repository]],
      [cliExecutable, ['--directory', f.repository, '--last-commit']],
      [cliExecutable, ['pr', '42', '--directory', f.repository]],
    ]) {
      assert.match(runFailure(binary, args, f.env), /Cannot run Git; check executables\.git/)
    }
  }
})

test('CLI reports why the input directory cannot open a review', async (t) => {
  const f = await fixture(t)
  for (const [input, message] of [
    ['missing', /repository path does not exist/],
    ['tracked.txt', /repository path is not a directory/],
    ['.git', /path is outside a Git worktree/],
  ]) {
    const stderr = runFailure(cliExecutable, ['--directory', path.join(f.repository, input)], f.env)
    assert.match(stderr, message)
    assert.doesNotMatch(stderr, /unable to launch/)
  }
})

test('CLI resolves both last-commit revisions and PR refs with the selected Git path', async (t) => {
  const f = await fixture(t)
  const root = await realpath(f.repository)
  const nested = path.join(root, 'nested')
  await mkdir(nested)
  // Fail before launch to avoid opening a native application or using a real remote.
  const record = '#!/bin/sh\nprintf \'%s\\n\' "$*" >> ' + quote(f.executables.git + '.calls') + '\n'
  const delegate = 'exec ' + quote(git) + ' "$@"\n'
  await writeFile(f.executables.git, record + 'case "$*" in *\'^1\'*) exit 7;; esac\n' + delegate)
  const env = { ...f.env, PATH: '/rvw-no-tools' }
  assert.match(runFailure(cliExecutable, ['--last-commit'], env, nested), /cannot resolve the first parent/)
  const calls = await readFile(f.executables.git + '.calls', 'utf8')
  assert.ok(calls.startsWith('-C ' + nested + ' rev-parse --show-toplevel\n'))
  assert.ok(calls.includes('-C ' + root + ' rev-parse --verify --end-of-options HEAD^{commit}\n'))
  assert.ok(calls.split('\n').some((line) => line.startsWith('-C ' + root + ' rev-parse') && line.endsWith('^1')))
  await writeFile(f.executables.git, record + 'case "$*" in *\'fetch --atomic\'*) exit 7;; esac\n' + delegate)
  let numericCalls
  for (const [args, cwd] of [
    [['pr', '42'], nested],
    [['--directory', nested, '--log-level', 'debug', 'pr', '42'], root],
    [['pr', '42', '--directory', nested, '--log-level', 'debug'], root],
    [['pr', 'https://github.com/owner/repo/pull/42'], nested],
    [['--directory', nested, 'pr', 'https://github.com/owner/repo/pull/42/changes'], root],
    [['pr', 'https://github.com/owner/repo/pull/42/commits#comment'], nested],
  ]) {
    await writeFile(f.executables.git + '.calls', '')
    const stderr = runFailure(cliExecutable, args, env, cwd)
    assert.match(stderr, /unable to fetch PR head and merge refs/)
    assert.doesNotMatch(stderr, /Usage:/)
    const prCalls = await readFile(f.executables.git + '.calls', 'utf8')
    assert.ok(prCalls.startsWith('-C ' + nested + ' rev-parse --show-toplevel\n'))
    assert.ok(prCalls.includes('-C ' + root + ' remote get-url origin\n'))
    assert.ok(prCalls.includes('-C ' + root + ' fetch --atomic origin '))
    assert.ok(prCalls.includes('refs/pull/42/head'))
    numericCalls ??= prCalls
    assert.equal(prCalls, numericCalls)
  }
})

test('HTTP duplicate reloads replace once and failed construction retains the current review', async (t) => {
  const f = await fixture(t)
  const request = await startServer(t, f)
  const before = (await request('diffs/active')).body
  await request('comments', { type: 'create_comment', body: 'discard', target: { kind: 'review' } })
  const resets = await Promise.all([
    request('review/reload', { type: 'reload_review' }),
    request('review/reload', { type: 'reload_review' }),
  ])
  assert.deepEqual(resets.map((result) => result.status).sort(), [200, 409])
  assert.equal((await request('review/session')).body.id, 2)
  assert.deepEqual((await request('comments')).body, [])
  assert.deepEqual((await request('diffs/active')).body, before)
  await request('comments', { type: 'create_comment', body: 'retain', target: { kind: 'review' } })
  const failed = await request('review/reload', {
    type: 'reload_review', source: { kind: 'working-tree', base: 'missing-commit' },
  })
  assert.equal(failed.status, 400)
  assert.equal(failed.body.error.code, 'invalid_revision')
  assert.equal((await request('review/session')).body.id, 2)
  assert.equal((await request('comments')).body[0].body, 'retain')
  assert.deepEqual((await request('diffs/active')).body, before)
  assert.equal((await request('review/reload', { type: 'reload_review' })).status, 200)
  assert.equal((await request('review/session')).body.id, 3)
  assert.deepEqual((await request('comments')).body, [])
})

test('HTTP reload rejects a parent worktree before running PR commands', async (t) => {
  const f = await fixture(t)
  const parent = path.dirname(f.repository)
  execFileSync(git, ['-C', parent, 'init', '--quiet'], { env: f.env })
  execFileSync(git, ['-C', parent, 'remote', 'add', 'origin', parent], { env: f.env })
  const input = path.join(f.repository, 'nested')
  await mkdir(input)
  const executable = path.join(parent, 'custom git')
  const calls = path.join(parent, 'git.calls')
  const script = '#!/bin/sh\nprintf \'%s\\n\' "$*" >> ' + quote(calls) + '\nexec ' + quote(git) + ' "$@"\n'
  await writeFile(executable, script, { mode: 0o755 })
  await f.configure({ executables: { git: executable } })
  const request = await startServer(t, f, f.env, input)
  const before = (await request('diffs/active')).body
  await rm(path.join(f.repository, '.git'), { recursive: true })
  await writeFile(calls, '')

  const reload = await request('review/reload', {
    type: 'reload_review', source: { kind: 'pull-request', number: 42 },
  })
  assert.equal(reload.body.error.code, 'reload_unavailable')
  assert.match((await readFile(calls, 'utf8')).trimEnd(), /^-C [^\n]+ rev-parse --show-toplevel$/)
  assert.equal((await request('review/session')).body.id, 1)
  assert.deepEqual((await request('diffs/active')).body, before)
})
