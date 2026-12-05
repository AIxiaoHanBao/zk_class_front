import { createRouter, createWebHistory, type RouteRecordRaw } from 'vue-router'
import type { MenuNode } from '@/api/types'
import Layout from '@/layout/Layout.vue'
import { useUserStore } from '@/stores/user'
import { tenantStore } from '@/utils/tenant'
import { tokenStore } from '@/utils/token'

// 菜单里的 component 字段（如 system/user/index）对应 src/views 下的文件
const views = import.meta.glob('../views/**/*.vue')

// 根路径跳到用户有权限的第一个菜单（登录后由菜单计算）
let homePath = '/dashboard'

const staticRoutes: RouteRecordRaw[] = [
  { path: '/login', name: 'login', component: () => import('@/views/login/index.vue'), meta: { title: '登录' } },
  // 初始密码：先改密码
  {
    path: '/password',
    name: 'password',
    component: () => import('@/views/login/password.vue'),
    meta: { title: '设置新密码' },
  },
  { path: '/', name: 'root', component: Layout, redirect: () => homePath, children: [] },
]

const notFound: RouteRecordRaw = {
  path: '/:pathMatch(.*)*',
  name: 'not-found',
  component: () => import('@/views/error/404.vue'),
  meta: { title: '页面不存在' },
}

export const router = createRouter({
  history: createWebHistory(),
  routes: staticRoutes,
})

function joinPath(parent: string, child: string): string {
  if (child.startsWith('/')) return child
  return `${parent.replace(/\/$/, '')}/${child}`
}

/** 把后端菜单树里的「菜单」节点展开成 Layout 的子路由 */
export function menusToRoutes(menus: MenuNode[], parentPath = ''): RouteRecordRaw[] {
  const routes: RouteRecordRaw[] = []
  for (const m of menus) {
    const full = joinPath(parentPath || '/', m.path)
    if (m.type === 'menu' && m.component) {
      const loader = views[`../views/${m.component}.vue`]
      routes.push({
        path: full,
        name: `menu-${m.id}`,
        component: loader ?? (() => import('@/views/error/404.vue')),
        meta: { title: m.name, icon: m.icon, perms: m.perms },
      })
    }
    if (m.children?.length) routes.push(...menusToRoutes(m.children, full))
  }
  return routes
}

let dynamicAdded = false

router.beforeEach(async (to) => {
  document.title = to.meta.title ? `${to.meta.title as string} · 知序管理端` : '知序管理端'
  if (to.path === '/login') return true
  if (!tokenStore.access) return { path: '/login', query: { redirect: to.fullPath } }

  const store = useUserStore()
  if (to.path === '/password') {
    if (!store.loaded) await store.loadMe().catch(() => undefined)
    return store.me?.user.must_change_password ? true : '/'
  }
  if (!dynamicAdded) {
    try {
      await store.loadMe()
    } catch {
      store.logout()
      return { path: '/login', query: { redirect: to.fullPath } }
    }
    // 批量导入 / 管理员重置的初始密码：改掉之前哪里都不能去
    if (store.me?.user.must_change_password) return { path: '/password', replace: true }
    // 选的学校已经进不去了（被移出 / 学校停用）：回到平台
    if (tenantStore.id && store.me?.tenant.current?.id !== tenantStore.id) {
      tenantStore.set(null)
      location.reload()
      return false
    }
    const routes = menusToRoutes(store.menus)
    // 学校管理员在平台里没有管理菜单：自动进入他的第一个学校
    if (!routes.length && !tenantStore.id && store.me?.tenant.mine.length) {
      tenantStore.set(store.me.tenant.mine[0].id)
      location.reload()
      return false
    }
    for (const r of routes) router.addRoute('root', r)
    router.addRoute(notFound)
    homePath = routes.find((r) => r.path === '/dashboard')?.path ?? routes[0]?.path ?? '/no-permission'
    dynamicAdded = true
    // 之前指向没有权限的默认页（如 /dashboard）时，改去第一个可用页面
    if (to.path === '/dashboard' && homePath !== '/dashboard') return { path: homePath, replace: true }
    return { ...to, replace: true } // 重新匹配刚加入的路由
  }
  return true
})

/** 退出登录时重置动态路由 */
export function resetRouter() {
  for (const r of router.getRoutes()) {
    if (typeof r.name === 'string' && (r.name.startsWith('menu-') || r.name === 'not-found')) {
      router.removeRoute(r.name)
    }
  }
  dynamicAdded = false
}
