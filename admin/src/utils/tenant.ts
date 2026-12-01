// 管理端当前选择的学校（空 = 平台）。切换后整页刷新，菜单和数据都按新学校重新加载
const KEY = 'kc_tenant'

export const tenantStore = {
  get id(): number | null {
    try {
      const v = Number(localStorage.getItem(KEY))
      return v > 0 ? v : null
    } catch {
      return null
    }
  },
  set(id: number | null) {
    try {
      if (id) localStorage.setItem(KEY, String(id))
      else localStorage.removeItem(KEY)
    } catch {
      /* 隐私模式下忽略 */
    }
  },
}
