import { defineStore } from 'pinia'
import { authApi } from '@/api'
import type { MeInfo, MenuNode } from '@/api/types'
import { tokenStore } from '@/utils/token'

export const SUPER_PERM = '*:*:*'

export const useUserStore = defineStore('user', {
  state: () => ({
    me: null as MeInfo | null,
  }),
  getters: {
    loaded: (s) => s.me !== null,
    perms: (s): Set<string> => new Set(s.me?.perms ?? []),
    menus: (s): MenuNode[] => s.me?.menus ?? [],
    displayName: (s) => s.me?.user.nickname || s.me?.user.username || '',
  },
  actions: {
    hasPerm(perm: string | string[]): boolean {
      const set = this.perms
      if (set.has(SUPER_PERM)) return true
      return (Array.isArray(perm) ? perm : [perm]).some((p) => set.has(p))
    },
    async login(username: string, password: string) {
      const t = await authApi.login(username, password)
      tokenStore.set(t.access_token, t.refresh_token)
      this.me = null
    },
    async loadMe() {
      this.me = await authApi.me()
      return this.me
    },
    logout() {
      tokenStore.clear()
      this.me = null
    },
  },
})
