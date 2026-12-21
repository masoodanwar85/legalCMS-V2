import { api } from '@/api/client'
import type { TwoStepSecret, TwoStepStatus, User } from '@/api/types'

export interface NotificationSettings {
  /** Reminders due for you (tasks, deadlines) are emailed once, as well as shown on screen. */
  emailReminders: boolean
  /** False when this server cannot send mail, so the setting does nothing yet. */
  emailAvailable: boolean
}

export interface Profile {
  user: User
  twoStep: TwoStepStatus
  notifications: NotificationSettings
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

/** Ends your other sign-ins; this one stays. */
export const changePassword = async (currentPassword: string, newPassword: string) =>
  (await api.post<{ message: string }>('/profile/password', { currentPassword, newPassword })).data

export const setEmailReminders = async (emailReminders: boolean) =>
  (await api.put<NotificationSettings>('/profile/notifications', { emailReminders })).data

/** Answers the same whether or not the address is known. */
export const requestPasswordReset = async (email: string) =>
  (await api.post<{ message: string }>('/auth/forgot-password', { email })).data

export const resetPassword = async (token: string, password: string) =>
  (await api.post<{ message: string }>('/auth/reset-password', { token, password })).data
