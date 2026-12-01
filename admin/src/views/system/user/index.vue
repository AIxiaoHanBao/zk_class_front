<script setup lang="ts">
import { ElMessage, ElMessageBox, type FormInstance } from 'element-plus'
import { onMounted, reactive, ref } from 'vue'
import { postApi, roleApi, userApi } from '@/api'
import type { PostRow, RoleRow, UserRow } from '@/api/types'
import { useUserStore } from '@/stores/user'
import ProfileDrawer from './ProfileDrawer.vue'

const profileUser = ref<UserRow | null>(null)

const rows = ref<UserRow[]>([])
const total = ref(0)
const loading = ref(false)
const query = reactive({ page: 1, size: 20, keyword: '', status: undefined as number | undefined })
const roles = ref<RoleRow[]>([])
const posts = ref<PostRow[]>([])

async function load() {
  loading.value = true
  try {
    const r = await userApi.list({ ...query, keyword: query.keyword || undefined })
    rows.value = r.items
    total.value = r.total
  } finally {
    loading.value = false
  }
}

const dialog = ref(false)
const formRef = ref<FormInstance>()
const editingId = ref<number | null>(null)
const form = reactive({
  username: '',
  password: '',
  nickname: '',
  email: '',
  phone: '',
  status: 1,
  role_ids: [] as number[],
  post_ids: [] as number[],
})

function openCreate() {
  editingId.value = null
  Object.assign(form, { username: '', password: '', nickname: '', email: '', phone: '', status: 1, role_ids: [], post_ids: [] })
  dialog.value = true
}

function openEdit(u: UserRow) {
  editingId.value = u.id
  Object.assign(form, {
    username: u.username,
    password: '',
    nickname: u.nickname,
    email: u.email ?? '',
    phone: u.phone ?? '',
    status: u.status,
    role_ids: u.roles.map((r) => r.id),
    post_ids: u.posts.map((p) => p.id),
  })
  dialog.value = true
}

async function save() {
  if (!(await formRef.value?.validate().catch(() => false))) return
  if (editingId.value) {
    const { username: _u, password: _p, ...data } = form
    await userApi.update(editingId.value, data)
  } else {
    await userApi.create(form)
  }
  ElMessage.success('已保存')
  dialog.value = false
  load()
}

async function remove(u: UserRow) {
  await ElMessageBox.confirm(`确定删除用户「${u.username}」？此操作不可恢复。`, '删除用户', { type: 'warning' })
  await userApi.remove(u.id)
  ElMessage.success('已删除')
  load()
}

async function resetPwd(u: UserRow) {
  const { value } = await ElMessageBox.prompt(`为「${u.username}」设置新密码（至少 8 位）`, '重置密码', {
    inputType: 'password',
    inputPattern: /^.{8,64}$/,
    inputErrorMessage: '密码长度 8–64 位',
  })
  await userApi.resetPassword(u.id, value)
  ElMessage.success('密码已重置，该用户需重新登录')
}

async function toggleStatus(u: UserRow, v: string | number | boolean) {
  await userApi.update(u.id, { status: v ? 1 : 0 })
  u.status = v ? 1 : 0
}

const store = useUserStore()

onMounted(async () => {
  load()
  // 只请求有权限的下拉数据，避免无权限时弹出 403 提示
  const [r, p] = await Promise.all([
    store.hasPerm('system:role:list') ? roleApi.list().catch(() => []) : [],
    store.hasPerm('system:post:list') ? postApi.list().catch(() => []) : [],
  ])
  roles.value = r
  posts.value = p
})
</script>

<template>
  <div class="kc-card">
    <div class="kc-toolbar">
      <el-input v-model="query.keyword" placeholder="用户名 / 昵称 / 手机" clearable style="width: 220px" @change="load" />
      <el-select v-model="query.status" placeholder="状态" clearable style="width: 120px" @change="load">
        <el-option label="正常" :value="1" />
        <el-option label="停用" :value="0" />
      </el-select>
      <div class="spacer" />
      <el-button v-perm="'system:user:create'" type="primary" icon="Plus" @click="openCreate">新增用户</el-button>
    </div>

    <el-table v-loading="loading" :data="rows" row-key="id">
      <el-table-column prop="username" label="用户名" min-width="120" />
      <el-table-column prop="nickname" label="昵称" min-width="110" />
      <el-table-column label="角色" min-width="160">
        <template #default="{ row }">
          <el-tag v-for="r in row.roles" :key="r.id" size="small" round class="tag">{{ r.name }}</el-tag>
        </template>
      </el-table-column>
      <el-table-column label="岗位" min-width="120">
        <template #default="{ row }">
          <span>{{ row.posts.map((p: { name: string }) => p.name).join('、') || '—' }}</span>
        </template>
      </el-table-column>
      <el-table-column label="状态" width="90">
        <template #default="{ row }">
          <el-switch
            :model-value="row.status === 1"
            :disabled="!$perm('system:user:update')"
            @change="(v: string | number | boolean) => toggleStatus(row, v)"
          />
        </template>
      </el-table-column>
      <el-table-column label="最近登录" min-width="160">
        <template #default="{ row }">{{ row.last_login_at ? new Date(row.last_login_at).toLocaleString() : '—' }}</template>
      </el-table-column>
      <el-table-column label="操作" width="260" fixed="right">
        <template #default="{ row }">
          <el-button link type="primary" @click="profileUser = row">画像</el-button>
          <el-button v-perm="'system:user:update'" link type="primary" @click="openEdit(row)">编辑</el-button>
          <el-button v-perm="'system:user:resetPwd'" link type="primary" @click="resetPwd(row)">重置密码</el-button>
          <el-button v-perm="'system:user:delete'" link type="danger" @click="remove(row)">删除</el-button>
        </template>
      </el-table-column>
    </el-table>
    <div class="kc-pager">
      <el-pagination
        v-model:current-page="query.page"
        v-model:page-size="query.size"
        :total="total"
        layout="total, sizes, prev, pager, next"
        @change="load"
      />
    </div>

    <el-dialog v-model="dialog" :title="editingId ? '编辑用户' : '新增用户'" width="520px">
      <el-form ref="formRef" :model="form" label-width="80px">
        <el-form-item
          label="用户名"
          prop="username"
          :rules="[{ required: true, pattern: /^[A-Za-z0-9_]{3,32}$/, message: '3–32 位字母、数字或下划线' }]"
        >
          <el-input v-model="form.username" :disabled="!!editingId" />
        </el-form-item>
        <el-form-item
          v-if="!editingId"
          label="密码"
          prop="password"
          :rules="[{ required: true, min: 8, max: 64, message: '8–64 位' }]"
        >
          <el-input v-model="form.password" type="password" show-password />
        </el-form-item>
        <el-form-item label="昵称"><el-input v-model="form.nickname" /></el-form-item>
        <el-form-item label="邮箱"><el-input v-model="form.email" /></el-form-item>
        <el-form-item label="手机"><el-input v-model="form.phone" /></el-form-item>
        <el-form-item label="角色">
          <el-select v-model="form.role_ids" multiple style="width: 100%">
            <el-option v-for="r in roles" :key="r.id" :label="r.name" :value="r.id" />
          </el-select>
        </el-form-item>
        <el-form-item label="岗位">
          <el-select v-model="form.post_ids" multiple style="width: 100%">
            <el-option v-for="p in posts" :key="p.id" :label="p.name" :value="p.id" />
          </el-select>
        </el-form-item>
        <el-form-item label="状态">
          <el-radio-group v-model="form.status">
            <el-radio :value="1">正常</el-radio>
            <el-radio :value="0">停用</el-radio>
          </el-radio-group>
        </el-form-item>
      </el-form>
      <template #footer>
        <el-button @click="dialog = false">取消</el-button>
        <el-button type="primary" @click="save">保存</el-button>
      </template>
    </el-dialog>
    <ProfileDrawer :user-id="profileUser?.id ?? null" :username="profileUser?.username ?? ''" @close="profileUser = null" />
  </div>
</template>

<style scoped>
.tag {
  margin-right: 4px;
}
</style>
