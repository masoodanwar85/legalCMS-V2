import { describe, expect, it } from 'vitest'
import { providerBadge, withoutEmptyKey, type AiProvider } from '../api'

const provider = (over: Partial<AiProvider> = {}): AiProvider => ({
  id: 1,
  kind: 'openai',
  kindLabel: 'OpenAI',
  name: 'OpenAI',
  isEnabled: true,
  model: 'gpt-zzt',
  baseUrl: '',
  priority: 1,
  hasKey: true,
  keyHint: 'WXYZ',
  lastCheckedAt: '',
  lastCheckStatus: '',
  lastCheckMessage: '',
  version: 1,
  ...over,
})

describe('AI provider helpers', () => {
  it('leaves an empty key out, so the saved key is kept', () => {
    expect(withoutEmptyKey({ name: 'A', apiKey: '   ' })).toEqual({ name: 'A' })
    expect(withoutEmptyKey({ name: 'A' })).toEqual({ name: 'A' })
    expect(withoutEmptyKey({ apiKey: ' sk-123456789 ' })).toEqual({ apiKey: 'sk-123456789' })
  })

  it('shows whether a provider is on, and a failed test', () => {
    expect(providerBadge(provider({ isEnabled: false })).label).toBe('Off')
    expect(providerBadge(provider()).label).toBe('On')
    expect(providerBadge(provider({ lastCheckStatus: 'failed' })).severity).toBe('warn')
  })
})
