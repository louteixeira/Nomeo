export type Tracked = {
  slug: string
  number: number
  url: string
  title: string
  state: 'OPEN' | 'MERGED' | 'CLOSED'
}
export type Check = { command: string; ok?: boolean; seconds?: number; tail?: string }
export type Details = {
  branch?: string
  checks: Check[]
  number?: number
  url?: string
  title?: string
  created?: boolean
  pushed?: string
  error?: string
}
