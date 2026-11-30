import type { Directive } from 'vue'
import { useUserStore } from '@/stores/user'

/** 按钮级权限：v-perm="'system:user:create'" 或 v-perm="['a', 'b']"（满足任一即可），没有权限时移除元素 */
export const vPerm: Directive<HTMLElement, string | string[]> = {
  mounted(el, binding) {
    if (!useUserStore().hasPerm(binding.value)) el.remove()
  },
}
