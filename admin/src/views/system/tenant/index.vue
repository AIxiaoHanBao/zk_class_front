<script setup lang="ts">
import { ElMessage, ElMessageBox, type FormInstance } from 'element-plus'
import { onMounted, reactive, ref } from 'vue'
import { tenantApi } from '@/api'
import type { TenantRow } from '@/api/types'
import { tenantStore } from '@/utils/tenant'

const rows = ref<TenantRow[]>([])
const total = ref(0)
const loading = ref(false)
const query = reactive({ page: 1, size: 20, keyword: '' })

async function load() {
  loading.value = true
  try {
    const r = await tenantApi.list({ ...query, keyword: query.keyword || undefined })
    rows.value = r.items
    total.value = r.total
  } finally {
    loading.value = false
  }
}

const fmtDate = (s: string | null) => (s ? new Date(s).toLocaleDateString('zh-CN') : '不限')

// ---- 新增 / 编辑 ----
const dialog = ref(false)
const formRef = ref<FormInstance>()
const editing = ref<TenantRow | null>(null)
const form = reactive({
  code: '',
  name: '',
  contact: '',
  phone: '',
  remark: '',
  expires_at: null as string | null,
  max_members: undefined as number | undefined,
  join_open: true,
  ai_pool_enabled: false,
  ai_pool_total: 0,
  admin_username: '',
})

function openCreate() {
  editing.value = null
  Object.assign(form, {
    code: '',
    name: '',
    contact: '',
    phone: '',
    remark: '',
    expires_at: null,
    max_members: undefined,
    join_open: true,
    ai_pool_enabled: false,
    ai_pool_total: 0,
    admin_username: '',
  })
  dialog.value = true
}

function openEdit(t: TenantRow) {
  editing.value = t
  Object.assign(form, {
    code: t.code,
    name: t.name,
    contact: t.contact,
    phone: t.phone,
    remark: t.remark,
    expires_at: t.expires_at,
    max_members: t.max_members ?? undefined,
    join_open: t.join_open,
    ai_pool_enabled: t.ai_pool_enabled,
    ai_pool_total: t.ai_pool_total,
    admin_username: '',
  })
  dialog.value = true
}

async function save() {
  if (!(await formRef.value?.validate().catch(() => false))) return
  const base = {
    name: form.name,
    contact: form.contact,
    phone: form.phone,
    remark: form.remark,
    join_open: form.join_open,
    ai_pool_enabled: form.ai_pool_enabled,
    ai_pool_total: form.ai_pool_total,
  }
  if (editing.value) {
    await tenantApi.update(editing.value.id, {
      ...base,
      expires_at: form.expires_at || null,
      clear_expires: !form.expires_at,
      max_members: form.max_members || null,
      clear_max_members: !form.max_members,
    })
  } else {
    await tenantApi.create({
      ...base,
      code: form.code,
      expires_at: form.expires_at || null,
      max_members: form.max_members || null,
      admin_username: form.admin_username.trim(),
    })
  }
  ElMessage.success('已保存')
  dialog.value = false
  load()
}

async function toggle(t: TenantRow) {
  if (t.status === 1) {
    await ElMessageBox.confirm(`停用「${t.name}」？停用后本校成员进不了学校（个人数据不受影响），可以随时恢复。`, '停用学校', {
      type: 'warning',
    })
  }
  await tenantApi.update(t.id, { status: t.status === 1 ? 0 : 1 })
  load()
}

async function resetCode(t: TenantRow) {
  await ElMessageBox.confirm('重置后旧的学校邀请码立即失效，已加入的成员不受影响。', '重置邀请码')
  const r = await tenantApi.resetCode(t.id)
  t.join_code = r.join_code
  ElMessage.success(`新邀请码：${r.join_code}`)
}

async function remove(t: TenantRow) {
  await ElMessageBox.confirm(`删除「${t.name}」？只能删除没有成员的学校。`, '删除学校', { type: 'warning' })
  await tenantApi.remove(t.id)
  load()
}

function enter(t: TenantRow) {
  tenantStore.set(t.id)
  location.href = '/system/user' // 进入学校，管理本校成员
}

function copy(code: string) {
  navigator.clipboard?.writeText(code)
  ElMessage.success('已复制邀请码')
}

onMounted(load)
</script>

<template>
  <div class="kc-card">
    <div class="kc-toolbar">
      <el-input v-model="query.keyword" placeholder="学校名 / 代码 / 联系人" clearable style="width: 240px" @change="load" />
      <div class="spacer" />
      <span class="hint">每个学校的成员、班级、学校课程、推送和配置相互隔离；平台课程所有学校共享</span>
      <el-button v-perm="'system:tenant:create'" type="primary" icon="Plus" @click="openCreate">新增学校</el-button>
    </div>
    <el-table v-loading="loading" :data="rows" row-key="id">
      <el-table-column label="学校" min-width="180">
        <template #default="{ row }">
          <div class="name">{{ row.name }}</div>
          <div class="muted">{{ row.code }}{{ row.contact ? ` · ${row.contact}` : '' }}{{ row.phone ? ` ${row.phone}` : '' }}</div>
        </template>
      </el-table-column>
      <el-table-column label="成员" width="110">
        <template #default="{ row }">{{ row.members }}{{ row.max_members ? ` / ${row.max_members}` : '' }}</template>
      </el-table-column>
      <el-table-column prop="classes" label="班级" width="70" />
      <el-table-column prop="courses" label="校本课程" width="90" />
      <el-table-column label="邀请码" width="140">
        <template #default="{ row }">
          <code class="code" @click="copy(row.join_code)">{{ row.join_code }}</code>
          <el-tag v-if="!row.join_open" size="small" type="info">关闭</el-tag>
        </template>
      </el-table-column>
      <el-table-column label="AI 点数池" min-width="150">
        <template #default="{ row }">
          <template v-if="row.ai_pool_enabled">
            <el-progress
              :percentage="row.ai_pool_total ? Math.min(100, Math.round((row.ai_pool_used / row.ai_pool_total) * 100)) : 100"
              :stroke-width="8"
              :status="row.ai_pool_used >= row.ai_pool_total ? 'exception' : undefined"
            >
              {{ row.ai_pool_used }}/{{ row.ai_pool_total }}
            </el-progress>
          </template>
          <span v-else class="muted">未开启（用个人点数）</span>
        </template>
      </el-table-column>
      <el-table-column label="服务到期" width="110">
        <template #default="{ row }">{{ fmtDate(row.expires_at) }}</template>
      </el-table-column>
      <el-table-column label="状态" width="90">
        <template #default="{ row }">
          <el-tag v-if="row.status !== 1" type="danger" size="small">停用</el-tag>
          <el-tag v-else-if="!row.usable" type="warning" size="small">已到期</el-tag>
          <el-tag v-else type="success" size="small">正常</el-tag>
        </template>
      </el-table-column>
      <el-table-column label="操作" width="300" fixed="right">
        <template #default="{ row }">
          <el-button link type="primary" @click="enter(row)">进入学校</el-button>
          <el-button v-perm="'system:tenant:update'" link type="primary" @click="openEdit(row)">编辑</el-button>
          <el-button v-perm="'system:tenant:update'" link type="primary" @click="resetCode(row)">重置邀请码</el-button>
          <el-button v-perm="'system:tenant:update'" link :type="row.status === 1 ? 'warning' : 'success'" @click="toggle(row)">
            {{ row.status === 1 ? '停用' : '启用' }}
          </el-button>
          <el-button v-perm="'system:tenant:delete'" link type="danger" @click="remove(row)">删除</el-button>
        </template>
      </el-table-column>
    </el-table>
    <div class="kc-pager">
      <el-pagination v-model:current-page="query.page" v-model:page-size="query.size" :total="total" layout="total, prev, pager, next" @change="load" />
    </div>

    <el-dialog v-model="dialog" :title="editing ? `编辑「${editing.name}」` : '新增学校'" width="560px">
      <el-form ref="formRef" :model="form" label-width="110px">
        <el-form-item
          label="学校代码"
          prop="code"
          :rules="[{ required: true, pattern: /^[a-z0-9_-]{2,32}$/, message: '2–32 位小写字母、数字、- 或 _' }]"
        >
          <el-input v-model="form.code" :disabled="!!editing" placeholder="如 bjsz（创建后不能改）" />
        </el-form-item>
        <el-form-item label="学校名称" prop="name" :rules="[{ required: true, message: '请填写学校名称' }]">
          <el-input v-model="form.name" maxlength="64" />
        </el-form-item>
        <el-form-item label="联系人">
          <el-input v-model="form.contact" maxlength="64" style="width: 48%" />
          <el-input v-model="form.phone" maxlength="32" placeholder="电话" style="width: 48%; margin-left: 4%" />
        </el-form-item>
        <el-form-item v-if="!editing" label="学校管理员">
          <el-input v-model="form.admin_username" placeholder="已注册的用户名（可稍后在学校里添加）" />
        </el-form-item>
        <el-form-item label="服务到期">
          <el-date-picker v-model="form.expires_at" type="date" value-format="YYYY-MM-DDT23:59:59+08:00" placeholder="不限" />
        </el-form-item>
        <el-form-item label="成员上限">
          <el-input-number v-model="form.max_members" :min="1" placeholder="不限" controls-position="right" />
        </el-form-item>
        <el-form-item label="允许邀请码加入"><el-switch v-model="form.join_open" /></el-form-item>
        <el-form-item label="AI 点数池">
          <el-switch v-model="form.ai_pool_enabled" />
          <el-input-number v-if="form.ai_pool_enabled" v-model="form.ai_pool_total" :min="0" :step="1000" style="margin-left: 12px" />
          <span v-if="form.ai_pool_enabled" class="hint">点</span>
        </el-form-item>
        <p v-if="form.ai_pool_enabled" class="hint pool">开启后，本校成员在学校里用 AI 扣学校的点数，不扣个人的；用完了在本校就不能再用 AI。</p>
        <el-form-item label="备注"><el-input v-model="form.remark" type="textarea" :rows="2" maxlength="255" /></el-form-item>
      </el-form>
      <template #footer>
        <el-button @click="dialog = false">取消</el-button>
        <el-button type="primary" @click="save">保存</el-button>
      </template>
    </el-dialog>
  </div>
</template>

<style scoped>
.name {
  font-weight: 600;
}
.muted,
.hint {
  color: var(--kc-muted);
  font-size: 12px;
}
.hint {
  margin-left: 8px;
}
.pool {
  margin: -8px 0 12px 110px;
}
.code {
  cursor: pointer;
  margin-right: 6px;
  letter-spacing: 1px;
}
</style>
