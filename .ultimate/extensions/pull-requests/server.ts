import { BACKGROUND_CONTEXT as context } from '@earendil-works/chord/context'
import type { Context } from '@earendil-works/chord/context'
import type { JsonValue } from '@earendil-works/chord/json'
import {
  defineDoc,
  defineExtension,
  defineTool,
  ROOT_CONVERSATION_ID,
} from '@earendil-works/pi-durable'
import type { ConversationId, ToolExecutionApi, Tx } from '@earendil-works/pi-durable'
import { obj, opt, str } from '@earendil-works/pi-schema'
import type { Details, Tracked } from './types.ts'

type Host = {
  projectRoot: string
  harness(): { commit<T>(change: (tx: Tx) => Promise<T>, context: Context): Promise<T> }
  need<S>(api: { name: string }): S
  invoke(
    name: string,
    action: string,
    args: JsonValue,
    signal: AbortSignal,
    conversationId?: ConversationId,
  ): Promise<unknown>
}
type ActionContext = {
  host: Host
  conversationId?: ConversationId
  signal: AbortSignal
  exec(
    command: string,
    args: string[],
    options?: { cwd?: string; timeout?: number },
  ): Promise<{ stdout: string; stderr: string }>
}
type Workspaces = {
  get(id: ConversationId, context: Context): Promise<{ path: string; state: string } | undefined>
  discard(id: ConversationId, context: Context): Promise<unknown>
}
type Lineage = {
  leaveNote(to: 'root', text: string, source: { from: ConversationId }): Promise<unknown>
}

const CHECKS = [
  { command: ['flutter', 'analyze'], timeout: 180 },
  { command: ['flutter', 'test'], timeout: 600 },
]
const SLUG = /^[a-z0-9]+(?:-[a-z0-9]+)*$/

export const PullRequests = defineDoc<{ prs: Record<string, Tracked> }>({
  kind: 'pull-requests.tracked',
  checkpointWhen: (_value, _ops, info) => info.deltasSinceBase >= 100,
  version: 1,
  scope: 'conversation',
  history: 'latest',
  fork: 'initial',
  initial: () => ({ prs: {} }),
})
export const docs = [PullRequests]

const tail = (text: string, lines = 30) => text.trimEnd().split('\n').slice(-lines).join('\n')

async function run(
  api: ToolExecutionApi<Details>,
  command: readonly string[],
  cwd: string,
  ctx: Context,
  timeout = 60,
) {
  let out = ''
  const result = await api.env!.exec(
    command,
    { cwd, timeout, onOutput: (text) => (out += text) },
    ctx,
  )
  if (!result.ok) return { code: -1, out: `${out}\n${result.error.message}` }
  return { code: result.value.exitCode, out }
}

async function git(api: ToolExecutionApi<Details>, cwd: string, ctx: Context, ...args: string[]) {
  const { code, out } = await run(api, ['git', ...args], cwd, ctx)
  if (code !== 0) throw new Error(`git ${args.join(' ')} failed:\n${tail(out, 10)}`)
  return out.trim()
}

export default function pullRequests(host: Host) {
  const workspaces = () => host.need<Workspaces>({ name: 'workspaces' })
  return defineExtension({
    name: 'pull-requests',
    tools: [
      defineTool({
        name: 'pull_request',
        deferred: true,
        description:
          "Deliver this branch's committed work to GitHub as a pull request João tests and merges himself. Runs flutter analyze and flutter test in your worktree, then pushes HEAD to feature/<slug> (never forced). The first call needs slug (kebab-case) and title and opens the PR against main with report as its description; later calls push to the same branch and add report as a PR comment saying what changed. Returns the PR number and URL. Never merge or push main yourself.",
        parameters: obj({
          report: str({ minLength: 1 }),
          title: opt(str({ minLength: 1, maxLength: 120 })),
          slug: opt(str({ minLength: 1, maxLength: 60 })),
        }),
        async execute(args, api: ToolExecutionApi<Details>, ctx) {
          const id = api.conversationId
          const details: Details = { checks: [] }
          const show = () => api.details(structuredClone(details), ctx)
          const fail = async (error: string) => {
            details.error = error
            await show()
            return { isError: true, output: [{ type: 'text' as const, text: error }], details }
          }
          const workspace = await workspaces().get(id, ctx)
          if (!workspace || workspace.state === 'removed' || !api.env)
            return fail("pull_request runs from a branch's own worktree; this conversation has none.")
          const cwd = workspace.path
          const tracked = await api.commit(async (tx) => {
            const pr = (await tx.doc(PullRequests, ROOT_CONVERSATION_ID)).prs[String(id)]
            return pr && { ...pr }
          }, ctx)
          const closedOnGithub = async () => {
            if (!tracked) return undefined
            const view = await run(api, ['gh', 'pr', 'view', String(tracked.number), '--json', 'state', '--jq', '.state'], cwd, ctx)
            if (view.code !== 0) return `gh pr view ${tracked.number} failed; nothing was pushed:\n${tail(view.out, 10)}`
            const state = view.out.trim()
            return state === 'OPEN'
              ? undefined
              : `PR #${tracked.number} is ${state.toLowerCase()} on GitHub; nothing was pushed. Start a new branch for more work.`
          }
          const closed = await closedOnGithub()
          if (closed) return fail(closed)
          if (!tracked) {
            if (!args.slug || !SLUG.test(args.slug))
              return fail('The first call needs slug in kebab-case, like word-collection.')
            if (!args.title) return fail('The first call needs title, the PR title.')
          }
          const slug = tracked?.slug ?? args.slug!
          const branch = `feature/${slug}`
          details.branch = branch
          if (await git(api, cwd, ctx, 'status', '--porcelain'))
            return fail('The worktree has uncommitted changes: commit them first.')
          await git(api, cwd, ctx, 'fetch', 'origin', 'main')
          if (!Number(await git(api, cwd, ctx, 'rev-list', '--count', 'origin/main..HEAD')))
            return fail('HEAD has no commits beyond origin/main: nothing to open a PR for.')
          if (!tracked) {
            const taken = await api.commit(
              async (tx) =>
                Object.values((await tx.doc(PullRequests, ROOT_CONVERSATION_ID)).prs).some(
                  (pr) => pr.slug === slug,
                ),
              ctx,
            )
            if (taken) return fail(`${branch} belongs to another conversation's PR; choose another slug.`)
          }
          const sha = await git(api, cwd, ctx, 'rev-parse', 'HEAD')
          details.checks = CHECKS.map(({ command }) => ({ command: command.join(' ') }))
          await show()
          for (const [index, check] of CHECKS.entries()) {
            const started = Date.now()
            const { code, out } = await run(api, check.command, cwd, ctx, check.timeout)
            details.checks[index] = {
              ...details.checks[index],
              ok: code === 0,
              seconds: Math.round((Date.now() - started) / 1000),
              ...(code === 0 ? {} : { tail: tail(out) }),
            }
            await show()
            if (code !== 0)
              return fail(`${check.command.join(' ')} failed; nothing was pushed. Fix it, commit and call pull_request again.`)
          }
          const closedNow = await closedOnGithub()
          if (closedNow) return fail(closedNow)
          const pushed = await run(api, ['git', 'push', 'origin', `${sha}:refs/heads/${branch}`], cwd, ctx, 120)
          if (pushed.code !== 0)
            return fail(
              tracked
                ? `git push to ${branch} was refused (never forced):\n${tail(pushed.out, 10)}\nIf someone else pushed to it, merge origin/${branch} into your branch first.`
                : `${branch} already exists on origin with other commits; choose another slug.`,
            )
          details.pushed = sha.slice(0, 7)
          let pr: Tracked
          if (tracked) {
            const body = `Updated to ${details.pushed}.\n\n${args.report}`
            const comment = await run(api, ['gh', 'pr', 'comment', String(tracked.number), '--body', body], cwd, ctx)
            if (comment.code !== 0) return fail(`Pushed, but gh pr comment failed:\n${tail(comment.out, 10)}`)
            pr = tracked
          } else {
            const existing = await run(api, ['gh', 'pr', 'list', '--head', branch, '--state', 'open', '--json', 'url,isCrossRepository', '--jq', '[.[] | select(.isCrossRepository | not)][0].url // ""'], cwd, ctx)
            const created = existing.code === 0 && existing.out.trim()
              ? existing
              : await run(
                  api,
                  ['gh', 'pr', 'create', '--base', 'main', '--head', branch, '--title', args.title!, '--body', args.report],
                  cwd,
                  ctx,
                )
            const url = created.out.match(/https:\/\/github\.com\/\S+\/pull\/(\d+)/)
            if (created.code !== 0 || !url)
              return fail(`Pushed ${branch}, but gh pr create failed:\n${tail(created.out, 10)}`)
            pr = { slug, number: Number(url[1]), url: url[0], title: args.title!, state: 'OPEN' }
            details.created = true
            await api.commit(async (tx) => {
              ;(await tx.doc(PullRequests, ROOT_CONVERSATION_ID)).prs[String(id)] = pr
            }, ctx)
          }
          Object.assign(details, { number: pr.number, url: pr.url, title: pr.title })
          await show()
          const text = `${details.created ? 'Opened' : 'Updated'} PR #${pr.number}: ${pr.url}\nChecks passed; pushed ${details.pushed} to ${branch}. Lead your report with the URL and stay open until João merges it.`
          return { output: [{ type: 'text' as const, text }], details }
        },
      }),
    ],
  })
}

type Summary = { number: number; conversation: number; url: string; title: string }
export const actions = {
  /** `{ number }` → the PR's live `{ state, title, url }`, for the card. */
  async status(args: JsonValue, ctx: ActionContext) {
    const number = args && typeof args === 'object' && !Array.isArray(args) ? args.number : undefined
    if (typeof number !== 'number' || !Number.isSafeInteger(number)) throw new Error('Expected { number }')
    const { stdout } = await ctx.exec('gh', ['pr', 'view', String(number), '--json', 'state,title,url'], {
      cwd: ctx.host.projectRoot,
    })
    return JSON.parse(stdout) as { state: Tracked['state']; title: string; url: string }
  },
  /**
   * No arguments → `{ main, merged, open, closed, failed }`: fetch origin and fast-forward local main only (a split or local
   * commits are reported, never merged); conclude the coordinator of each tracked PR GitHub shows as merged, discard
   * its worktree and note root.
   */
  async sync(_args: JsonValue, ctx: ActionContext) {
    const cwd = ctx.host.projectRoot
    const git = async (...args: string[]) => (await ctx.exec('git', args, { cwd })).stdout.trim()
    await git('fetch', 'origin', '--prune')
    const [ahead, behind] = (await git('rev-list', '--left-right', '--count', 'main...origin/main'))
      .split(/\s+/)
      .map(Number)
    let main: string
    if (ahead && behind)
      main = `split: local main has ${ahead} commit(s) origin lacks and origin has ${behind} new; not merged, ask João.`
    else if (ahead) main = `local main is ${ahead} commit(s) ahead of origin; they reach GitHub only through a PR.`
    else if (!behind) main = 'local main equals origin/main.'
    else {
      if ((await git('symbolic-ref', '--short', 'HEAD')) === 'main') await git('merge', '--ff-only', 'origin/main')
      else await git('fetch', '.', 'origin/main:main')
      main = `fast-forwarded local main by ${behind} commit(s) to ${await git('rev-parse', '--short', 'main')}.`
    }
    const harness = ctx.host.harness()
    const prs = await harness.commit(
      async (tx) =>
        Object.fromEntries(
          Object.entries((await tx.doc(PullRequests, ROOT_CONVERSATION_ID)).prs).map(([key, pr]) => [key, { ...pr }]),
        ),
      context,
    )
    const open = Object.entries(prs).filter(([, pr]) => pr.state === 'OPEN')
    const result = {
      main,
      merged: [] as Summary[],
      open: [] as Summary[],
      closed: [] as Summary[],
      failed: [] as (Summary & { error: string })[],
    }
    for (const [key, pr] of open) {
      const id = Number(key) as ConversationId
      const summary = { number: pr.number, conversation: id, url: pr.url, title: pr.title }
      try {
        const { stdout } = await ctx.exec('gh', ['pr', 'view', String(pr.number), '--json', 'state', '--jq', '.state'], { cwd })
        const state = stdout.trim() as Tracked['state']
        if (!['OPEN', 'MERGED', 'CLOSED'].includes(state)) {
          result.failed.push({ ...summary, error: `gh pr view ${pr.number} returned ${JSON.stringify(stdout.slice(0, 80))}` })
          continue
        }
        if (state === 'OPEN') {
          result.open.push(summary)
          continue
        }
        if (state === 'MERGED') {
          await ctx.host.invoke('conversations', 'conclude', { ids: [id] }, ctx.signal, ctx.conversationId)
          const workspaces = ctx.host.need<Workspaces>({ name: 'workspaces' })
          const workspace = await workspaces.get(id, context)
          if (workspace && workspace.state !== 'removed') await workspaces.discard(id, context)
          await ctx.host
            .need<Lineage>({ name: 'lineage' })
            .leaveNote('root', `PR #${pr.number} merged on GitHub: ${pr.title} (#${id}).`, { from: id })
          result.merged.push(summary)
        } else result.closed.push(summary)
        await harness.commit(async (tx) => {
          ;(await tx.doc(PullRequests, ROOT_CONVERSATION_ID)).prs[key].state = state
        }, context)
      } catch (error) {
        result.failed.push({ ...summary, error: error instanceof Error ? error.message : String(error) })
      }
    }
    return result
  },
}
