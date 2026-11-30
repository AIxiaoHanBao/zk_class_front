<script setup lang="ts">
import { ElMessage, ElMessageBox } from 'element-plus'
import type Node from 'element-plus/es/components/tree/src/model/node'
import { computed, ref, watch } from 'vue'
import { courseApi } from '@/api'
import type { CourseItemNode, CourseRow, ItemKind } from '@/api/types'

const props = defineProps<{ course: CourseRow }>()
const visible = defineModel<boolean>({ required: true })
const emit = defineEmits<{ changed: [] }>()

const items = ref<CourseItemNode[]>([])
const loading = ref(false)
/** 新内容加到哪里：0 = 课程根目录（el-select 会把 null 当成未选），否则是章节 id */
const target = ref(0)
const parentId = () => target.value || null

async function load() {
  loading.value = true
  try {
    items.value = (await courseApi.detail(props.course.id)).items
    if (target.value && !items.value.some((i) => i.id === target.value)) target.value = 0
  } finally {
    loading.value = false
  }
}

watch(
  () => [visible.value, props.course.id],
  () => {
    if (visible.value) {
      target.value = 0
      load()
    }
  },
  { immediate: true },
)

const chapters = computed(() => items.value.filter((i) => i.kind === 'chapter'))

function changed() {
  emit('changed')
  return load()
}

// ---------- 添加 ----------
async function ask(title: string, opts: { placeholder?: string; pattern?: RegExp; error?: string; textarea?: boolean; optional?: boolean } = {}) {
  const { value } = await ElMessageBox.prompt('', title, {
    inputPlaceholder: opts.placeholder,
    inputType: opts.textarea ? 'textarea' : 'text',
    inputValidator: (v) => {
      if (!v?.trim()) return opts.optional ? true : '不能为空'
      if (opts.pattern && !opts.pattern.test(v.trim())) return opts.error ?? '格式不对'
      return true
    },
  })
  return (value ?? '').trim()
}

async function addChapter() {
  const title = await ask('新建章节', { placeholder: '如「第一章 行列式」' })
  const c = await courseApi.addItem(props.course.id, { kind: 'chapter', title })
  target.value = c.id
  await changed()
}

async function addLink() {
  const title = await ask('链接名称', { placeholder: '如「第 1 讲 回放」' })
  const url = await ask('链接地址', { placeholder: 'https://', pattern: /^https?:\/\//, error: '请填写 http(s) 开头的地址' })
  await courseApi.addItem(props.course.id, { kind: 'link', title, url, parent_id: parentId() })
  await changed()
}

async function addText() {
  const title = await ask('标题', { placeholder: '如「阅读教材第 3 章」' })
  const content = await ask('说明（可选）', { textarea: true, optional: true })
  await courseApi.addItem(props.course.id, { kind: 'text', title, content, parent_id: parentId() })
  await changed()
}

// ---------- 上传 ----------
const MIME_BY_EXT: Record<string, string> = {
  mp4: 'video/mp4', mov: 'video/quicktime', webm: 'video/webm', mkv: 'video/x-matroska', m4v: 'video/x-m4v',
  jpg: 'image/jpeg', jpeg: 'image/jpeg', png: 'image/png', gif: 'image/gif', webp: 'image/webp',
  pdf: 'application/pdf', txt: 'text/plain', md: 'text/markdown',
  doc: 'application/msword', docx: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  ppt: 'application/vnd.ms-powerpoint', pptx: 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  xls: 'application/vnd.ms-excel', xlsx: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
}
const ACCEPT = Object.keys(MIME_BY_EXT).map((e) => `.${e}`).join(',')
const MAX = 2 * 1024 ** 3

function mimeOf(f: File) {
  return MIME_BY_EXT[f.name.split('.').pop()?.toLowerCase() ?? ''] ?? f.type
}
function kindOf(mime: string): ItemKind {
  if (mime.startsWith('video/')) return 'video'
  if (mime.startsWith('image/')) return 'image'
  return 'doc'
}

const fileInput = ref<HTMLInputElement>()
const uploading = ref<{ name: string; index: number; total: number; percent: number } | null>(null)

async function onFiles(e: Event) {
  const input = e.target as HTMLInputElement
  const files = Array.from(input.files ?? [])
  input.value = ''
  if (!files.length) return
  const tooBig = files.find((f) => f.size > MAX)
  if (tooBig) return ElMessage.error(`「${tooBig.name}」超过 2GB`)
  let ok = 0
  try {
    for (const [i, f] of files.entries()) {
      uploading.value = { name: f.name, index: i + 1, total: files.length, percent: 0 }
      const mime = mimeOf(f)
      const file = await courseApi.upload(f, mime, (p) => uploading.value && (uploading.value.percent = p))
      const title = f.name.replace(/\.[^.]+$/, '')
      await courseApi.addItem(props.course.id, { kind: kindOf(mime), title, file_id: file.id, parent_id: parentId() })
      ok++
    }
  } finally {
    uploading.value = null
    if (ok) {
      ElMessage.success(`已上传 ${ok} 个文件`)
      await changed()
    }
  }
}

// ---------- 节点操作 ----------
async function rename(it: CourseItemNode) {
  const { value } = await ElMessageBox.prompt('', '重命名', { inputValue: it.title, inputValidator: (v) => !!v?.trim() || '不能为空' })
  await courseApi.updateItem(props.course.id, it.id, { title: value.trim() })
  await changed()
}

async function remove(it: CourseItemNode) {
  const isChapter = it.kind === 'chapter'
  await ElMessageBox.confirm(
    isChapter ? `删除章节「${it.title}」和下面的全部课时？` : `删除「${it.title}」？`,
    '删除',
    { type: 'warning' },
  )
  await courseApi.removeItem(props.course.id, it.id)
  await changed()
}

async function preview(it: CourseItemNode) {
  if (it.kind === 'link') return window.open(it.url, '_blank', 'noopener')
  if (it.kind === 'text') return ElMessageBox.alert(it.content || '（没有说明）', it.title)
  const { url } = await courseApi.fileUrl(props.course.id, it.id)
  window.open(url, '_blank', 'noopener')
}

// ---------- 拖拽排序 ----------
type DropType = 'prev' | 'inner' | 'next'
function allowDrop(dragging: Node, drop: Node, type: DropType) {
  const d = dragging.data as CourseItemNode
  const t = drop.data as CourseItemNode
  if (d.kind === 'chapter') return type !== 'inner' && drop.level === 1 // 章节只能在根目录排序
  if (type === 'inner') return t.kind === 'chapter' // 课时只能放进章节
  return true
}
const allowDrag = () => true

async function onDrop() {
  // el-tree 已经改好了 items 的结构，按当前顺序整体提交
  const order: { id: number; parent_id: number | null; sort: number }[] = []
  items.value.forEach((n, i) => {
    order.push({ id: n.id, parent_id: null, sort: i + 1 })
    n.children?.forEach((c, j) => order.push({ id: c.id, parent_id: n.id, sort: j + 1 }))
  })
  await courseApi.reorder(props.course.id, order).catch(load)
  await changed()
}

const ICON: Record<ItemKind, string> = {
  chapter: 'Folder',
  video: 'VideoPlay',
  doc: 'Document',
  image: 'Picture',
  link: 'Link',
  text: 'Tickets',
}

function sizeText(n?: number) {
  if (!n) return ''
  const u = ['B', 'KB', 'MB', 'GB']
  let i = 0
  let v = n
  while (v >= 1024 && i < u.length - 1) {
    v /= 1024
    i++
  }
  return `${v.toFixed(i ? 1 : 0)} ${u[i]}`
}
</script>

<template>
  <el-drawer v-model="visible" :title="`章节与课件 · ${course.title}`" size="min(680px, 100%)" destroy-on-close>
    <div class="bar">
      <span class="label">添加到</span>
      <el-select v-model="target" style="width: 200px">
        <el-option :value="0" label="课程根目录" />
        <el-option v-for="c in chapters" :key="c.id" :value="c.id" :label="c.title" />
      </el-select>
      <el-button icon="FolderAdd" @click="addChapter">新建章节</el-button>
      <el-button type="primary" icon="Upload" :loading="!!uploading" @click="fileInput?.click()">上传课件</el-button>
      <el-dropdown trigger="click">
        <el-button icon="Plus">更多</el-button>
        <template #dropdown>
          <el-dropdown-menu>
            <el-dropdown-item icon="Link" @click="addLink">添加链接</el-dropdown-item>
            <el-dropdown-item icon="Tickets" @click="addText">文本 / 待办</el-dropdown-item>
          </el-dropdown-menu>
        </template>
      </el-dropdown>
      <input ref="fileInput" type="file" multiple :accept="ACCEPT" hidden @change="onFiles" />
    </div>

    <div v-if="uploading" class="upload">
      <div class="upload-name">正在上传（{{ uploading.index }}/{{ uploading.total }}）：{{ uploading.name }}</div>
      <el-progress :percentage="uploading.percent" />
    </div>

    <p class="hint">拖动可以调整顺序；课时可以拖进章节。视频、PDF / Office 文档、图片，单个不超过 2GB。</p>

    <el-tree
      v-loading="loading"
      :data="items"
      node-key="id"
      default-expand-all
      draggable
      :allow-drop="allowDrop"
      :allow-drag="allowDrag"
      :props="{ label: 'title', children: 'children' }"
      :expand-on-click-node="false"
      empty-text="还没有内容：先新建章节，或直接上传课件"
      @node-drop="onDrop"
    >
      <template #default="{ data }">
        <div class="node">
          <el-icon :class="['kind', data.kind]"><component :is="ICON[data.kind as ItemKind]" /></el-icon>
          <span class="node-title" :class="{ chapter: data.kind === 'chapter' }">{{ data.title }}</span>
          <span v-if="data.file" class="node-sub">{{ data.file.filename }} · {{ sizeText(data.file.size) }}</span>
          <span v-else-if="data.kind === 'link'" class="node-sub">{{ data.url }}</span>
          <span class="actions">
            <el-button v-if="data.kind !== 'chapter'" link size="small" @click.stop="preview(data)">查看</el-button>
            <el-button v-else link size="small" @click.stop="target = data.id">设为添加位置</el-button>
            <el-button link size="small" @click.stop="rename(data)">重命名</el-button>
            <el-button link size="small" type="danger" @click.stop="remove(data)">删除</el-button>
          </span>
        </div>
      </template>
    </el-tree>
  </el-drawer>
</template>

<style scoped>
.bar {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
  align-items: center;
}
.label {
  color: var(--kc-muted);
  font-size: 13px;
}
.upload {
  margin-top: 12px;
  padding: 12px;
  border-radius: 12px;
  background: var(--el-color-primary-light-9);
}
.upload-name {
  font-size: 13px;
  margin-bottom: 6px;
}
.hint {
  color: var(--kc-muted);
  font-size: 12px;
  margin: 12px 0;
}
.node {
  flex: 1;
  display: flex;
  align-items: center;
  gap: 8px;
  min-width: 0;
  padding-right: 4px;
}
.kind {
  color: var(--kc-primary);
}
.kind.chapter {
  color: var(--kc-navy);
}
.node-title {
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
}
.node-title.chapter {
  font-weight: 600;
}
.node-sub {
  color: var(--kc-muted);
  font-size: 12px;
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
  min-width: 0;
  flex: 1;
}
.actions {
  margin-left: auto;
  flex: none;
}
:deep(.el-tree-node__content) {
  height: 40px;
  border-radius: 8px;
}
</style>
