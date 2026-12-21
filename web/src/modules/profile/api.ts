import { api } from '@/api/client'
import type { TwoStepSecret, TwoStepStatus, User } from '@/api/types'

export interface Profile {
  user: User
  twoStep: TwoStepStatus
}

export const getProfile = async () => (await api.get<Profile>('/profile')).data

export const beginTwoStep = async () =>
  (await api.post<TwoStepSecret>('/profile/two-step/setup', {})).data

/** @returns The recovery codes, shown once. */
export const confirmTwoStep = async (code: string) =>
  (await api.post<{ recoveryCodes: string[] }>('/profile/two-step/confirm', { code })).data
    .recoveryCodes

export const disableTwoStep = async (password: string) =>
  (await api.post<TwoStepStatus>('/profile/two-step/disable', { password })).data
