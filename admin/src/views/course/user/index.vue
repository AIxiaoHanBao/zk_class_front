<script setup lang="ts">
import { ElMessage, ElMessageBox } from 'element-plus'
import { onMounted, reactive, ref } from 'vue'
import { useRouter } from 'vue-router'
import { userCourseApi } from '@/api'
import type { CourseDetail, CourseItemNode, ItemKind, UserCourseRow } from '@/api/types'

const router = useRouter()
const rows = ref<UserCourseRow[]>([])
const total = ref(0)
const loading = ref(false)
const query = reactive({ keyword: '', page: 1, size: 20 })

async function load() {
  loading.value = true
  try {
    const r = await userCourseApi.list(query)
    rows.value = r.items
    total.value = r.total
  } finally {
    loading.value = false
  }
}

function search() {
  query.page = 1
  load()
}

// ---------- 查看 ----------
const drawer = ref(false)
const detail = ref<(CourseDetail & { owner: UserCourseRow['owner'] }) | null>(null)
async function view(c: UserCourseRow) {
  detail.value = null
  drawer.value = true
  detail.value = await userCourseApi.detail(c.id)
}

async function preview(it: CourseItemNode) {
  if (it.kind === 'link') return window.open(it.url, '_blank', 'noopener')
  if (it.kind === 'text') return ElMessageBox.alert(it.content || '（没有内容）', it.title)
  const { url } = await userCourseApi.fileUrl(detail.value!.id, it.id)
  window.open(url, '_blank', 'noopener')
}

// ---------- 操作 ----------
async function remove(c: UserCourseRow) {
  await ElMessageBox.confirm(
    `删除「${c.owner.nickname || c.owner.username}」的课程「${c.title}」？课程和课件文件会一起删除，不能恢复，操作会记录到操作日志。`,
    '删除用户课程',
    { type: 'warning', confirmButtonText: '删除' },
  )
  await userCourseApi.remove(c.id)
  ElMessage.success('已删除')
  drawer.value = false
  load()
}

async function copy(c: UserCourseRow) {
  await ElMessageBox.confirm(`把「${c.title}」复制成系统课程（草稿）？复制后可以在「课程库」里编辑再发布。`, '复制为系统课程')
  await userCourseApi.copyToSystem(c.id)
  ElMessage({ type: 'success', message: '已复制到课程库（草稿）', duration: 4000 })
  router.push('/course/library')
}

const ICON: Record<ItemKind, string> = {
  chapter: 'Folder',
  video: 'VideoPlay',
  doc: 'Document',
  image: 'Picture',
  link: 'Link',
  text: 'Tickets',
}
const fmtSize = (n: number) => (n >= 1024 ** 3 ? `${(n / 1024 ** 3).toFixed(1)} GB` : n >= 1024 ** 2 ? `${(n / 1024 ** 2).toFixed(1)} MB` : `${Math.ceil(n / 1024)} KB`)
const fmt = (s: string) => new Date(s).toLocaleString('zh-CN', { hour12: false })

onMounted(load)
</script>

<template>
  <div class="kc-card">
    <div class="kc-toolbar">
      <el-input
        v-model="query.keyword"
        placeholder="搜索课程名、用户名或昵称"
        clearable
        prefix-icon="Search"
        style="width: 260px"
        @keyup.enter="search"
        @clear="search"
      />
      <span class="hint">用户自建的课程默认只有本人可见；在这里查看、删除都会记录到操作日志。</span>
    </div>

    <el-table v-loading="loading" :data="rows" row-key="id">
      <el-table-column label="课程" min-width="200">
        <template #default="{ row }">
          <div class="title">{{ row.title }}</div>
          <div class="sub">
            <el-tag v-for="t in row.tags.slice(0, 3)" :key="t" size="small" round effect="plain">{{ t }}</el-tag>
            <span v-if="row.source_course_id">复制自系统课程</span>
          </div>
        </template>
      </el-table-column>
      <el-table-column label="所有者" min-width="140">
        <template #default="{ row }">{{ row.owner.nickname || row.owner.username }}<span class="muted"> @{{ row.owner.username }}</span></template>
      </el-table-column>
      <el-table-column prop="lesson_count" label="课时" width="70" />
      <el-table-column label="占用空间" width="100">
        <template #default="{ row }">{{ fmtSize(row.storage_bytes) }}</template>
      </el-table-column>
      <el-table-column label="更新时间" width="170">
        <template #default="{ row }">{{ fmt(row.updated_at) }}</template>
      </el-table-column>
      <el-table-column label="操作" width="220" fixed="right">
        <template #default="{ row }">
          <el-button link type="primary" @click="view(row)">查看</el-button>
          <el-button v-perm="'course:user:copy'" link type="primary" @click="copy(row)">复制为系统课程</el-button>
          <el-button v-perm="'course:user:delete'" link type="danger" @click="remove(row)">删除</el-button>
        </template>
      </el-table-column>
    </el-table>
    <div class="kc-pager">
      <el-pagination
        v-model:current-page="query.page"
        v-model:page-size="query.size"
        :total="total"
        layout="total, prev, pager, next"
        @current-change="load"
      />
    </div>

    <el-drawer v-model="drawer" :title="detail ? detail.title : '课程'" size="min(600px, 100%)">
      <div v-if="detail" v-loading="!detail">
        <p class="muted">所有者：{{ detail.owner?.nickname || detail.owner?.username }} @{{ detail.owner?.username }}</p>
        <p v-if="detail.description">{{ detail.description }}</p>
        <el-tree :data="detail.items" node-key="id" default-expand-all :props="{ label: 'title', children: 'children' }" :expand-on-click-node="false">
          <template #default="{ data }">
            <div class="node">
              <el-icon class="kind"><component :is="ICON[data.kind as ItemKind]" /></el-icon>
              <span>{{ data.title }}</span>
              <span v-if="data.file" class="muted">{{ data.file.filename }}</span>
              <el-button v-if="data.kind !== 'chapter'" link size="small" class="act" @click.stop="preview(data)">查看</el-button>
            </div>
          </template>
        </el-tree>
      </div>
    </el-drawer>
  </div>
</template>

<style scoped>
.hint,
.muted {
  color: var(--kc-muted);
  font-size: 12px;
}
.title {
  font-weight: 600;
}
.sub {
  display: flex;
  gap: 6px;
  margin-top: 4px;
  color: var(--kc-muted);
  font-size: 12px;
}
.node {
  flex: 1;
  display: flex;
  gap: 8px;
  align-items: center;
  min-width: 0;
}
.kind {
  color: var(--kc-primary);
}
.act {
  margin-left: auto;
}
</style>
