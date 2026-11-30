<script setup lang="ts">
import { ElMessage, ElMessageBox, type FormInstance } from 'element-plus'
import { onMounted, reactive, ref } from 'vue'
import { postApi, roleApi } from '@/api'
import type { PostRow, RoleRow } from '@/api/types'
import { useUserStore } from '@/stores/user'

const rows = ref<PostRow[]>([])
const roles = ref<RoleRow[]>([])
const loading = ref(false)

async function load() {
  loading.value = true
  try {
    rows.value = await postApi.list()
  } finally {
    loading.value = false
  }
}

const roleName = (id: number | null) => roles.value.find((r) => r.id === id)?.name ?? '—'

const dialog = ref(false)
const formRef = ref<FormInstance>()
const editingId = ref<number | null>(null)
const form = reactive({ code: '', name: '', sort: 0, status: 1, default_role_id: null as number | null, remark: '' })

function open(p: PostRow | null) {
  editingId.value = p?.id ?? null
  Object.assign(
    form,
    p
      ? { code: p.code, name: p.name, sort: p.sort, status: p.status, default_role_id: p.default_role_id, remark: p.remark }
      : { code: '', name: '', sort: 0, status: 1, default_role_id: null, remark: '' },
  )
  dialog.value = true
}

async function save() {
  if (!(await formRef.value?.validate().catch(() => false))) return
  if (editingId.value) await postApi.update(editingId.value, form)
  else await postApi.create(form)
  ElMessage.success('已保存')
  dialog.value = false
  load()
}

async function remove(p: PostRow) {
  await ElMessageBox.confirm(`确定删除岗位「${p.name}」？`, '删除岗位', { type: 'warning' })
  await postApi.remove(p.id)
  ElMessage.success('已删除')
  load()
}

onMounted(async () => {
  load()
  if (useUserStore().hasPerm('system:role:list')) roles.value = await roleApi.list().catch(() => [])
})
</script>

<template>
  <div class="kc-card">
    <div class="kc-toolbar">
      <span class="hint">给岗位设置默认角色后，分配该岗位的用户会自动获得这个角色。</span>
      <div class="spacer" />
      <el-button v-perm="'system:post:create'" type="primary" icon="Plus" @click="open(null)">新增岗位</el-button>
    </div>
    <el-table v-loading="loading" :data="rows" row-key="id">
      <el-table-column prop="name" label="名称" min-width="120" />
      <el-table-column prop="code" label="编码" min-width="120" />
      <el-table-column label="默认角色" min-width="120">
        <template #default="{ row }">{{ roleName(row.default_role_id) }}</template>
      </el-table-column>
      <el-table-column prop="sort" label="排序" width="80" />
      <el-table-column label="状态" width="80">
        <template #default="{ row }">{{ row.status === 1 ? '正常' : '停用' }}</template>
      </el-table-column>
      <el-table-column prop="remark" label="备注" min-width="140" />
      <el-table-column v-if="$perm(['system:post:update', 'system:post:delete'])" label="操作" width="140" fixed="right">
        <template #default="{ row }">
          <el-button v-perm="'system:post:update'" link type="primary" @click="open(row)">编辑</el-button>
          <el-button v-perm="'system:post:delete'" link type="danger" @click="remove(row)">删除</el-button>
        </template>
      </el-table-column>
    </el-table>

    <el-dialog v-model="dialog" :title="editingId ? '编辑岗位' : '新增岗位'" width="480px">
      <el-form ref="formRef" :model="form" label-width="80px">
        <el-form-item label="编码" prop="code" :rules="[{ required: true, message: '请输入编码' }]">
          <el-input v-model="form.code" />
        </el-form-item>
        <el-form-item label="名称" prop="name" :rules="[{ required: true, message: '请输入名称' }]">
          <el-input v-model="form.name" />
        </el-form-item>
        <el-form-item label="默认角色">
          <el-select v-model="form.default_role_id" clearable style="width: 100%">
            <el-option v-for="r in roles" :key="r.id" :label="r.name" :value="r.id" />
          </el-select>
        </el-form-item>
        <el-form-item label="排序"><el-input-number v-model="form.sort" :min="0" /></el-form-item>
        <el-form-item label="状态">
          <el-radio-group v-model="form.status">
            <el-radio :value="1">正常</el-radio>
            <el-radio :value="0">停用</el-radio>
          </el-radio-group>
        </el-form-item>
        <el-form-item label="备注"><el-input v-model="form.remark" /></el-form-item>
      </el-form>
      <template #footer>
        <el-button @click="dialog = false">取消</el-button>
        <el-button type="primary" @click="save">保存</el-button>
      </template>
    </el-dialog>
  </div>
</template>

<style scoped>
.hint {
  color: var(--kc-muted);
  font-size: 13px;
}
</style>
