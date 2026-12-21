import { api } from '@/api/client'

/** A service the firm can add (OpenAI, Claude, Gemini, ...). */
export interface AiProviderKind {
  kind: string
  label: string
  /** False only for a local OpenAI-compatible server, which may need none. */
  keyNeeded: boolean
  /** True when the firm types the service's address in. */
  ownUrl: boolean
  baseUrl: string
}

/** One of the firm's providers. The key itself never comes back. */
export interface AiProvider {
  id: number
  kind: string
  kindLabel: string
  name: string
  isEnabled: boolean
  model: string
  baseUrl: string
  /** Tried in this order, lowest first. */
  priority: number
  hasKey: boolean
  /** The last four characters of the saved key. */
  keyHint: string
  lastCheckedAt: string
  lastCheckStatus: '' | 'ok' | 'failed'
  lastCheckMessage: string
  version: number
}

export interface AiProviderInput {
  kind?: string
  name?: string
  model?: string
  baseUrl?: string
  /** Replaces the saved key. Leave out to keep it. */
  apiKey?: string
  removeKey?: boolean
  isEnabled?: boolean
  priority?: number
  version?: number
}

export interface AiProviderTest {
  status: 'ok' | 'failed'
  message: string
  provider: AiProvider
}

export async function listAiProviders(): Promise<{
  providers: AiProvider[]
  kinds: AiProviderKind[]
}> {
  const res = await api.get<AiProvider[]>('/ai-providers')
  return { providers: res.data, kinds: (res.meta.kinds ?? []) as AiProviderKind[] }
}

export const createAiProvider = async (input: AiProviderInput) =>
  (await api.post<AiProvider>('/ai-providers', withoutEmptyKey(input))).data

export const updateAiProvider = async (id: number, input: AiProviderInput) =>
  (await api.patch<AiProvider>(`/ai-providers/${id}`, withoutEmptyKey(input))).data

export const deleteAiProvider = async (id: number) => {
  await api.delete<null>(`/ai-providers/${id}`)
}

export const testAiProvider = async (id: number) =>
  (await api.post<AiProviderTest>(`/ai-providers/${id}/test`, {})).data

export const listAiModels = async (id: number) =>
  (await api.post<string[]>(`/ai-providers/${id}/models`, {})).data

/**
 * An empty key box means "keep the saved key", so it is not sent at all.
 * Sending "" would read as a key that is too short.
 */
export function withoutEmptyKey(input: AiProviderInput): AiProviderInput {
  const out = { ...input }
  if (!out.apiKey?.trim()) delete out.apiKey
  else out.apiKey = out.apiKey.trim()
  return out
}

/** How a provider's state reads on the list. */
export function providerBadge(p: AiProvider): { label: string; severity: string } {
  if (!p.isEnabled) return { label: 'Off', severity: 'secondary' }
  if (p.lastCheckStatus === 'failed') return { label: 'On, last test failed', severity: 'warn' }
  return { label: 'On', severity: 'success' }
}
