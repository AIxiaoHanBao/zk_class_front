<script setup lang="ts">
import { ElMessageBox } from 'element-plus'
import logoMark from '@/assets/logo-mark.png'
import { computed, onMounted, ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { authApi, tenantApi } from '@/api'
import type { TenantBrief } from '@/api/types'
import { resetRouter } from '@/router'
import { useUserStore } from '@/stores/user'
import { tenantStore } from '@/utils/tenant'
import { tokenStore } from '@/utils/token'
import SideMenuItem from './SideMenuItem.vue'

const store = useUserStore()
const route = useRoute()
const router = useRouter()
// 窄屏（手机 / 小窗口）默认收起侧边栏
const collapsed = ref(window.matchMedia('(max-width: 768px)').matches)
const dark = ref(document.documentElement.classList.contains('dark'))

const active = computed(() => route.path)

// ---- 当前学校 ----
// 平台管理员可以进任何学校，也可以回到「平台」；学校管理员只能在自己所在的学校之间切换
const isPlatform = computed(() => store.hasPerm('system:tenant:list'))
const schools = ref<TenantBrief[]>([])
const current = computed(() => store.me?.tenant.current?.id ?? 0)
onMounted(async () => {
  schools.value = store.me?.tenant.mine ?? []
  if (isPlatform.value) {
    const r = await tenantApi.list({ page: 1, size: 100 })
    const mine = new Set(schools.value.map((s) => s.id))
    schools.value = [...schools.value, ...r.items.filter((t) => !mine.has(t.id))]
  }
})
function switchTenant(id: number) {
  if (id === current.value) return
  tenantStore.set(id || null)
  location.href = '/' // 整页刷新：菜单、权限、数据都按新学校重新加载
}
const roleNames = computed(() => store.me?.roles.join('、') ?? '')

function toggleDark() {
  dark.value = !dark.value
  document.documentElement.classList.toggle('dark', dark.value)
}

async function onCommand(cmd: string) {
  if (cmd === 'logout') {
    store.logout()
    resetRouter()
    router.replace('/login')
  } else if (cmd === 'password') {
    const { value: oldPwd } = await ElMessageBox.prompt('请输入原密码', '修改密码', { inputType: 'password' })
    const { value: newPwd } = await ElMessageBox.prompt('请输入新密码（至少 8 位）', '修改密码', {
      inputType: 'password',
      inputPattern: /^.{8,64}$/,
      inputErrorMessage: '密码长度 8–64 位',
    })
    const t = await authApi.changePassword(oldPwd, newPwd)
    tokenStore.set(t.access_token, t.refresh_token)
    ElMessageBox.alert('密码已修改，其他设备上的登录已失效', '完成')
  }
}
</script>

<template>
  <el-container class="layout">
    <el-aside :width="collapsed ? '64px' : '220px'" class="aside">
      <div class="brand">
        <img class="logo" :src="logoMark" alt="知序" />
        <span v-show="!collapsed" class="title">知序 · 管理端</span>
      </div>
      <el-menu :default-active="active" :collapse="collapsed" router class="menu">
        <SideMenuItem v-for="m in store.menus" :key="m.id" :node="m" parent-path="/" />
      </el-menu>
    </el-aside>
    <el-container>
      <el-header class="header">
        <el-button text circle @click="collapsed = !collapsed">
          <el-icon><component :is="collapsed ? 'Expand' : 'Fold'" /></el-icon>
        </el-button>
        <span class="crumb">{{ route.meta.title }}</span>
        <div class="spacer" />
        <el-select
          v-if="schools.length || isPlatform"
          :model-value="current"
          filterable
          class="tenant"
          :class="{ school: current }"
          @change="switchTenant"
        >
          <template #prefix><el-icon><OfficeBuilding /></el-icon></template>
          <el-option v-if="isPlatform" :value="0" label="平台（全部学校）" />
          <el-option v-for="s in schools" :key="s.id" :value="s.id" :label="s.name" />
        </el-select>
        <el-button text circle :title="dark ? '浅色' : '深色'" @click="toggleDark">
          <el-icon><component :is="dark ? 'Sunny' : 'Moon'" /></el-icon>
        </el-button>
        <el-dropdown @command="onCommand">
          <span class="user">
            <el-avatar :size="28">{{ store.displayName.slice(0, 1) }}</el-avatar>
            <span class="wide-only">{{ store.displayName }}</span>
            <el-tag size="small" round class="wide-only">{{ roleNames }}</el-tag>
          </span>
          <template #dropdown>
            <el-dropdown-menu>
              <el-dropdown-item command="password">修改密码</el-dropdown-item>
              <el-dropdown-item command="logout" divided>退出登录</el-dropdown-item>
            </el-dropdown-menu>
          </template>
        </el-dropdown>
      </el-header>
      <el-main class="main">
        <router-view />
      </el-main>
    </el-container>
  </el-container>
</template>

<style scoped>
.layout {
  height: 100%;
}
.aside {
  background: var(--kc-sidebar);
  border-right: 1px solid var(--kc-border);
  transition: width 0.2s;
  overflow-x: hidden;
}
.brand {
  height: 60px;
  display: flex;
  align-items: center;
  gap: 10px;
  padding: 0 16px;
  white-space: nowrap;
}
.logo {
  width: 32px;
  height: 32px;
  object-fit: contain;
  flex: none;
}
.title {
  font-weight: 700;
  color: var(--kc-navy);
}
html.dark .title {
  color: var(--kc-text);
}
.menu {
  border-right: none;
  background: transparent;
}
.header {
  display: flex;
  align-items: center;
  gap: 8px;
  background: var(--kc-surface);
  border-bottom: 1px solid var(--kc-border);
}
.tenant {
  width: 200px;
}
.tenant.school :deep(.el-select__wrapper) {
  box-shadow: 0 0 0 1px var(--el-color-primary) inset;
}
@media (max-width: 768px) {
  .tenant {
    width: 140px;
  }
}
.crumb {
  font-weight: 500;
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
}
.header {
  padding: 0 12px;
}
@media (max-width: 768px) {
  .wide-only {
    display: none;
  }
  .main {
    padding: 12px;
  }
}
.spacer {
  flex: 1;
}
.user {
  display: flex;
  align-items: center;
  gap: 8px;
  cursor: pointer;
  outline: none;
}
.main {
  background: var(--kc-bg);
}
</style>
