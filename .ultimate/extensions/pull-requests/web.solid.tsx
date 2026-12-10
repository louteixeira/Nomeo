import { Check, ExternalLink, LoaderCircle, Minus, X } from '@lucide/solid'
import { For, Show } from 'solid-js'
import { Tool, ToolContent, ToolHeader, ToolOutput, ToolSection } from '@/components/ai/tool.solid.tsx'
import { actionRef, cn, defineWebExtension, useAction, useToolDuration } from '@/sdk/solid'
import type { SolidToolProps } from '@/sdk/solid'
import type { Details } from './types.ts'

type State = 'OPEN' | 'MERGED' | 'CLOSED'
/** `{ number }` → the PR's live state, title and URL from GitHub. */
const StatusAction = actionRef<{ number: number }, { state: State; title: string; url: string }>(
  'pull-requests',
  'status',
)

const tone: Record<State, string> = {
  OPEN: 'text-success',
  MERGED: 'text-brand',
  CLOSED: 'text-muted-foreground',
}

function LiveState(props: { number: number; fallback: string }) {
  const status = useAction(StatusAction, () => ({ number: props.number }), { focus: true, onError: () => {} })
  return (
    <span class={cn('truncate', status.data() ? tone[status.data()!.state] : '')}>
      {status.data()?.state.toLowerCase() ?? props.fallback}
    </span>
  )
}

function PullRequestCall(props: SolidToolProps) {
  const duration = useToolDuration(() => props.call)
  const details = () => props.call.details as Details | undefined
  const failed = () => props.call.status === 'error' || !!details()?.error
  const running = () => props.call.status === 'running' || props.call.status === 'pending'
  const title = () => {
    const pr = details()
    if (pr?.number) return `PR #${pr.number} · ${pr.title}`
    return String(props.call.args.title ?? pr?.branch ?? 'pull request')
  }
  return (
    <Tool>
      <ToolHeader
        aria-label={`Toggle pull_request call ${props.call.id}`}
        meta={
          <Show
            when={details()?.number}
            fallback={<span class={failed() ? 'text-error' : ''}>{failed() ? 'not pushed' : duration()}</span>}
          >
            {(number) => (
              <>
                <span class="text-muted-foreground">{details()!.created ? 'opened' : 'updated'}</span>
                <LiveState fallback="open" number={number()} />
              </>
            )}
          </Show>
        }
        name="pull_request"
        state={props.call.status}
        title={title()}
      />
      <Show when={details()?.url || details()?.checks.length}>
        <div class="space-y-1 border-t border-border/80 px-2.5 py-1.5 font-mono text-[11px]">
          <Show when={details()?.url}>
            {(url) => (
              <a
                class="flex min-w-0 items-center gap-1.5 text-brand underline-offset-2 hover:underline"
                href={url()}
                rel="noreferrer"
                target="_blank"
              >
                <ExternalLink class="size-3 shrink-0" />
                <span class="truncate">{url()}</span>
                <span class="shrink-0 text-muted-foreground">
                  {details()!.branch} @ {details()!.pushed}
                </span>
              </a>
            )}
          </Show>
          <For each={details()?.checks}>
            {(check) => (
              <div class="flex items-center gap-1.5">
                <Show
                  when={check.ok !== undefined}
                  fallback={
                    running() ? (
                      <LoaderCircle class="size-3 shrink-0 animate-spin text-brand" />
                    ) : (
                      <Minus class="size-3 shrink-0 text-muted-foreground" />
                    )
                  }
                >
                  {check.ok ? (
                    <Check class="size-3 shrink-0 text-success" />
                  ) : (
                    <X class="size-3 shrink-0 text-error" />
                  )}
                </Show>
                <span
                  class={
                    check.ok === false
                      ? 'text-error'
                      : check.ok === undefined && !running()
                        ? 'text-muted-foreground'
                        : 'text-foreground/90'
                  }
                >
                  {check.command}
                </span>
                <Show when={check.ok === undefined && !running()}>
                  <span class="text-muted-foreground">skipped</span>
                </Show>
                <Show when={check.seconds !== undefined}>
                  <span class="text-muted-foreground tabular-nums">{check.seconds}s</span>
                </Show>
              </div>
            )}
          </For>
        </div>
      </Show>
      <ToolContent>
        <For each={details()?.checks.filter((check) => check.tail)}>
          {(check) => <ToolOutput isError label={check.command} output={check.tail!} />}
        </For>
        <Show when={props.call.args.report}>
          <ToolSection label={details()?.created ? 'Description' : 'Comment'}>
            <pre class="max-h-60 overflow-auto whitespace-pre-wrap text-foreground/90">
              {String(props.call.args.report)}
            </pre>
          </ToolSection>
        </Show>
        <ToolOutput isError={failed()} output={props.call.output} />
      </ToolContent>
    </Tool>
  )
}

export default defineWebExtension({ tools: { pull_request: PullRequestCall } })
