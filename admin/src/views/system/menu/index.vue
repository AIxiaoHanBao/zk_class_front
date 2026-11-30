<script setup lang="ts">
import { ElMessage, ElMessageBox, type FormInstance } from 'element-plus'
import { computed, onMounted, reactive, ref } from 'vue'
import { menuApi } from '@/api'
import type { MenuNode } from '@/api/types'

const client = ref<'admin' | 'app'>('admin')
const tree = ref<MenuNode[]>([])
const loading = ref(false)

async function load() {
  loading.value = true
  try {
    tree.value = await menuApi.tree(client.value)
  } finally {
    loading.value = false
  }
}

const TYPES = { dir: '目录', menu: '菜单', button: '按钮' } as const

const dialog = ref(false)
const formRef = ref<FormInstance>()
const editingId = ref<number | null>(null)
const empty = () => ({
  parent_id: 0,
  name: '',
  type: 'menu' as MenuNode['type'],
  client: client.value,
  path: '',
  component: '',
  perms: '',
  icon: '',
  sort: 0,
  visible: true,
  status: 1,
})
const form = reactive(empty())

// 上级菜单选择：排除按钮
const parentOptions = computed(() => {
  const strip = (nodes: MenuNode[]): MenuNode[] =>
    nodes.filter((n) => n.type !== 'button').map((n) => ({ ...n, children: strip(n.children) }))
  return [{ id: 0, name: '根目录', children: strip(tree.value) }]
})

function openCreate(parent?: MenuNode) {
  editingId.value = null
  Object.assign(form, empty(), {
    parent_id: parent?.id ?? 0,
    type: parent ? (parent.type === 'menu' ? 'button' : 'menu') : 'dir',
  })
  dialog.value = true
}

function openEdit(m: MenuNode) {
  editingId.value = m.id
  const { children: _c, id: _i, ...rest } = m
  Object.assign(form, rest)
  dialog.value = true
}

async function save() {
  if (!(await formRef.value?.validate().catch(() => false))) return
  if (editingId.value) await menuApi.update(editingId.value, form)
  else await menuApi.create(form)
  ElMessage.success('已保存（菜单变化在用户重新登录或刷新页面后生效）')
  dialog.value = false
  load()
}

async function remove(m: MenuNode) {
  await ElMessageBox.confirm(`确定删除「${m.name}」？`, '删除菜单', { type: 'warning' })
  await menuApi.remove(m.id)
  ElMessage.success('已删除')
  load()
}

onMounted(load)
</script>

<template>
  <div class="kc-card">
    <div class="kc-toolbar">
      <el-radio-group v-model="client" @change="load">
        <el-radio-button value="admin">管理端菜单</el-radio-button>
        <el-radio-button value="app">App 用户端入口</el-radio-button>
      </el-radio-group>
      <div class="spacer" />
      <el-button v-perm="'system:menu:create'" type="primary" icon="Plus" @click="openCreate()">新增</el-button>
    </div>
    <el-table v-loading="loading" :data="tree" row-key="id" default-expand-all :tree-props="{ children: 'children' }">
      <el-table-column prop="name" label="名称" min-width="180" />
      <el-table-column label="类型" width="80">
        <template #default="{ row }">
          <el-tag size="small" round :type="row.type === 'button' ? 'info' : row.type === 'dir' ? 'warning' : 'primary'">
            {{ TYPES[row.type as keyof typeof TYPES] }}
          </el-tag>
        </template>
      </el-table-column>
      <el-table-column label="图标" width="70">
        <template #default="{ row }">
          <el-icon v-if="row.icon && client === 'admin'"><component :is="row.icon" /></el-icon>
          <span v-else class="muted">{{ row.icon }}</span>
        </template>
      </el-table-column>
      <el-table-column prop="perms" label="权限标识" min-width="180" />
      <el-table-column prop="path" label="路由" min-width="120" />
      <el-table-column prop="component" label="组件" min-width="160" />
      <el-table-column prop="sort" label="排序" width="70" />
      <el-table-column label="显示" width="70">
        <template #default="{ row }">{{ row.visible ? '是' : '否' }}</template>
      </el-table-column>
      <el-table-column v-if="$perm(['system:menu:create', 'system:menu:update', 'system:menu:delete'])" label="操作" width="200" fixed="right">
        <template #default="{ row }">
          <el-button v-if="row.type !== 'button'" v-perm="'system:menu:create'" link type="primary" @click="openCreate(row)">
            新增下级
          </el-button>
          <el-button v-perm="'system:menu:update'" link type="primary" @click="openEdit(row)">编辑</el-button>
          <el-button v-perm="'system:menu:delete'" link type="danger" @click="remove(row)">删除</el-button>
        </template>
      </el-table-column>
    </el-table>

    <el-dialog v-model="dialog" :title="editingId ? '编辑菜单' : '新增菜单'" width="560px">
      <el-form ref="formRef" :model="form" label-width="90px">
        <el-form-item label="上级">
          <el-tree-select
            v-model="form.parent_id"
            :data="parentOptions"
            :props="{ label: 'name', children: 'children' }"
            node-key="id"
            check-strictly
            default-expand-all
            style="width: 100%"
          />
        </el-form-item>
        <el-form-item label="类型">
          <el-radio-group v-model="form.type">
            <el-radio v-for="(label, value) in TYPES" :key="value" :value="value">{{ label }}</el-radio>
          </el-radio-group>
        </el-form-item>
        <el-form-item label="名称" prop="name" :rules="[{ required: true, message: '请输入名称' }]">
          <el-input v-model="form.name" />
        </el-form-item>
        <el-form-item v-if="form.type !== 'button'" label="路由路径">
          <el-input v-model="form.path" :placeholder="client === 'app' ? '/home' : '目录写 /xxx，子菜单写相对路径'" />
        </el-form-item>
        <el-form-item v-if="form.type === 'menu' && client === 'admin'" label="组件路径">
          <el-input v-model="form.component" placeholder="对应 src/views 下的文件，如 system/user/index" />
        </el-form-item>
        <el-form-item label="权限标识">
          <el-input v-model="form.perms" placeholder="模块:资源:操作，如 system:user:create" />
        </el-form-item>
        <el-form-item v-if="form.type !== 'button'" label="图标">
          <el-input v-model="form.icon" :placeholder="client === 'app' ? 'Material 图标名，如 home' : 'Element Plus 图标名，如 Setting'" />
        </el-form-item>
        <el-form-item label="排序"><el-input-number v-model="form.sort" :min="0" /></el-form-item>
        <el-form-item label="显示">
          <el-switch v-model="form.visible" />
        </el-form-item>
        <el-form-item label="状态">
          <el-radio-group v-model="form.status">
            <el-radio :value="1">启用</el-radio>
            <el-radio :value="0">停用</el-radio>
          </el-radio-group>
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
.muted {
  color: var(--kc-muted);
  font-size: 12px;
}
</style>
