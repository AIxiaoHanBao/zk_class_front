<script setup lang="ts">
import { ElMessage, ElMessageBox, type ElTree, type FormInstance } from 'element-plus'
import { nextTick, onMounted, reactive, ref } from 'vue'
import { menuApi, roleApi } from '@/api'
import type { MenuNode, RoleRow } from '@/api/types'

const SCOPES = [
  { value: 'all', label: '全部数据' },
  { value: 'class', label: '自己班级' },
  { value: 'self', label: '仅本人' },
]
const scopeLabel = (v: string) => SCOPES.find((s) => s.value === v)?.label ?? v

const rows = ref<RoleRow[]>([])
const loading = ref(false)
const menuTree = ref<MenuNode[]>([])

async function load() {
  loading.value = true
  try {
    rows.value = await roleApi.list()
  } finally {
    loading.value = false
  }
}

const dialog = ref(false)
const formRef = ref<FormInstance>()
const treeRef = ref<InstanceType<typeof ElTree>>()
const editing = ref<RoleRow | null>(null)
const form = reactive({ code: '', name: '', data_scope: 'self', status: 1, sort: 0, remark: '' })

/** 按客户端分成两组虚拟根节点（id 为负数，保存时过滤掉） */
function groupByClient(nodes: MenuNode[]): MenuNode[] {
  const group = (id: number, name: string, client: 'admin' | 'app'): MenuNode => ({
    id, parent_id: 0, name, type: 'dir', client, path: '', component: '', perms: '',
    icon: '', sort: 0, visible: true, status: 1,
    children: nodes.filter((n) => n.client === client),
  })
  return [group(-1, '管理端', 'admin'), group(-2, 'App 用户端', 'app')]
}

/** 只把叶子节点设为选中，父节点由树自动计算半选，避免勾父级时整棵子树被全选 */
function leafIds(nodes: MenuNode[], selected: Set<number>, out: number[] = []): number[] {
  for (const n of nodes) {
    if (n.children.length) leafIds(n.children, selected, out)
    else if (selected.has(n.id)) out.push(n.id)
  }
  return out
}

async function open(role: RoleRow | null) {
  editing.value = role
  Object.assign(
    form,
    role
      ? { code: role.code, name: role.name, data_scope: role.data_scope, status: role.status, sort: role.sort, remark: role.remark }
      : { code: '', name: '', data_scope: 'self', status: 1, sort: 0, remark: '' },
  )
  dialog.value = true
  if (!menuTree.value.length) menuTree.value = groupByClient(await menuApi.tree())
  const ids = role ? new Set(await roleApi.menuIds(role.id)) : new Set<number>()
  await nextTick()
  treeRef.value?.setCheckedKeys(leafIds(menuTree.value, ids))
}

async function save() {
  if (!(await formRef.value?.validate().catch(() => false))) return
  const tree = treeRef.value!
  const menu_ids = [...(tree.getCheckedKeys() as number[]), ...(tree.getHalfCheckedKeys() as number[])].filter(
    (id) => id > 0,
  )
  if (editing.value) {
    const { code: _c, ...data } = form
    await roleApi.update(editing.value.id, { ...data, menu_ids })
  } else {
    await roleApi.create({ ...form, menu_ids })
  }
  ElMessage.success('已保存，相关用户的权限已刷新')
  dialog.value = false
  load()
}

async function remove(r: RoleRow) {
  await ElMessageBox.confirm(`确定删除角色「${r.name}」？`, '删除角色', { type: 'warning' })
  await roleApi.remove(r.id)
  ElMessage.success('已删除')
  load()
}

const treeLabel = (data: MenuNode) => `${data.name}${data.perms ? `（${data.perms}）` : ''}`

onMounted(load)
</script>

<template>
  <div class="kc-card">
    <div class="kc-toolbar">
      <span class="hint">超级管理员拥有全部权限；内置角色不可删除。</span>
      <div class="spacer" />
      <el-button v-perm="'system:role:create'" type="primary" icon="Plus" @click="open(null)">新增角色</el-button>
    </div>
    <el-table v-loading="loading" :data="rows" row-key="id">
      <el-table-column prop="name" label="名称" min-width="120" />
      <el-table-column prop="code" label="编码" min-width="120" />
      <el-table-column label="数据范围" width="110">
        <template #default="{ row }">{{ scopeLabel(row.data_scope) }}</template>
      </el-table-column>
      <el-table-column label="状态" width="80">
        <template #default="{ row }">
          <el-tag :type="row.status === 1 ? 'success' : 'info'" size="small" round>
            {{ row.status === 1 ? '正常' : '停用' }}
          </el-tag>
        </template>
      </el-table-column>
      <el-table-column label="内置" width="70">
        <template #default="{ row }">{{ row.built_in ? '是' : '' }}</template>
      </el-table-column>
      <el-table-column prop="remark" label="备注" min-width="160" />
      <el-table-column v-if="$perm(['system:role:update', 'system:role:delete'])" label="操作" width="160" fixed="right">
        <template #default="{ row }">
          <template v-if="row.code !== 'super_admin'">
            <el-button v-perm="'system:role:update'" link type="primary" @click="open(row)">编辑权限</el-button>
            <el-button v-if="!row.built_in" v-perm="'system:role:delete'" link type="danger" @click="remove(row)">
              删除
            </el-button>
          </template>
        </template>
      </el-table-column>
    </el-table>

    <el-dialog v-model="dialog" :title="editing ? `编辑角色：${editing.name}` : '新增角色'" width="640px" top="6vh">
      <el-form ref="formRef" :model="form" label-width="80px">
        <el-form-item
          label="编码"
          prop="code"
          :rules="[{ required: true, pattern: /^[a-z][a-z0-9_]{1,63}$/, message: '小写字母开头，可含数字和下划线' }]"
        >
          <el-input v-model="form.code" :disabled="!!editing" />
        </el-form-item>
        <el-form-item label="名称" prop="name" :rules="[{ required: true, message: '请输入名称' }]">
          <el-input v-model="form.name" />
        </el-form-item>
        <el-form-item label="数据范围">
          <el-radio-group v-model="form.data_scope">
            <el-radio v-for="s in SCOPES" :key="s.value" :value="s.value">{{ s.label }}</el-radio>
          </el-radio-group>
        </el-form-item>
        <el-form-item label="状态">
          <el-radio-group v-model="form.status" :disabled="editing?.built_in">
            <el-radio :value="1">正常</el-radio>
            <el-radio :value="0">停用</el-radio>
          </el-radio-group>
        </el-form-item>
        <el-form-item label="排序"><el-input-number v-model="form.sort" :min="0" /></el-form-item>
        <el-form-item label="备注"><el-input v-model="form.remark" /></el-form-item>
        <el-form-item label="菜单权限">
          <div class="tree">
            <el-tree
              ref="treeRef"
              :data="menuTree"
              node-key="id"
              show-checkbox
              default-expand-all
              :props="{ label: treeLabel, children: 'children' }"
            />
          </div>
        </el-form-item>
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
.tree {
  width: 100%;
  max-height: 340px;
  overflow: auto;
  border: 1px solid var(--kc-border);
  border-radius: 10px;
  padding: 8px;
}
</style>
