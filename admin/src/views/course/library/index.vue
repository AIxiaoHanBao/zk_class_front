<script setup lang="ts">
import { ElMessage, ElMessageBox, type FormInstance } from 'element-plus'
import { onMounted, reactive, ref } from 'vue'
import { courseApi } from '@/api'
import type { CourseRow, CourseStatus } from '@/api/types'
import { useUserStore } from '@/stores/user'
import ContentEditor from './ContentEditor.vue'

const store = useUserStore()
const STATUS: Record<CourseStatus, { label: string; type: 'info' | 'success' | 'warning' }> = {
  draft: { label: '草稿', type: 'info' },
  published: { label: '已发布', type: 'success' },
  offline: { label: '已下架', type: 'warning' },
}

const rows = ref<CourseRow[]>([])
const total = ref(0)
const loading = ref(false)
const query = reactive({ keyword: '', status: '', page: 1, size: 20 })

async function load() {
  loading.value = true
  try {
    const r = await courseApi.list(query)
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

// ---------- 课程信息 ----------
const dialog = ref(false)
const formRef = ref<FormInstance>()
const editingId = ref<number | null>(null)
const form = reactive({ title: '', description: '', category: '', tagText: '', difficulty: 0 })

function open(c: CourseRow | null) {
  editingId.value = c?.id ?? null
  Object.assign(form, {
    title: c?.title ?? '',
    description: c?.description ?? '',
    category: c?.category ?? '',
    tagText: c?.tags.join(' ') ?? '',
    difficulty: c?.difficulty ?? 0,
  })
  dialog.value = true
}

async function save() {
  if (!(await formRef.value?.validate().catch(() => false))) return
  const data = {
    title: form.title.trim(),
    description: form.description.trim(),
    category: form.category.trim(),
    difficulty: form.difficulty,
    tags: form.tagText.split(/[\s,，、]+/).filter(Boolean),
  }
  if (editingId.value) {
    await courseApi.update(editingId.value, data)
  } else {
    const c = await courseApi.create({ ...data, status: 'draft' })
    editingId.value = null
    dialog.value = false
    ElMessage.success('已创建，接着添加章节和课件')
    await load()
    editContent(c)
    return
  }
  ElMessage.success('已保存')
  dialog.value = false
  load()
}

async function setStatus(c: CourseRow, status: CourseStatus) {
  if (status === 'published' && !c.lesson_count) {
    await ElMessageBox.confirm('这门课还没有课时，确定发布吗？', '发布课程', { type: 'warning' })
  }
  if (status === 'offline') {
    await ElMessageBox.confirm('下架后不再出现在课程广场，已加入的用户仍可以继续学习。', '下架课程', { type: 'warning' })
  }
  await courseApi.update(c.id, { status })
  ElMessage.success(status === 'published' ? '已发布' : '已下架')
  load()
}

async function remove(c: CourseRow) {
  await ElMessageBox.confirm(`确定删除「${c.title}」？课件文件会一起删除，不能恢复。`, '删除课程', { type: 'warning' })
  await courseApi.remove(c.id)
  ElMessage.success('已删除')
  load()
}

// ---------- 章节和课件 ----------
const editor = ref(false)
const editorCourse = ref<CourseRow | null>(null)
function editContent(c: CourseRow) {
  editorCourse.value = c
  editor.value = true
}

const fmt = (s: string) => new Date(s).toLocaleString('zh-CN', { hour12: false })

onMounted(load)
</script>

<template>
  <div class="kc-card">
    <div class="kc-toolbar">
      <el-input
        v-model="query.keyword"
        placeholder="搜索课程名称、分类"
        clearable
        prefix-icon="Search"
        style="width: 220px"
        @keyup.enter="search"
        @clear="search"
      />
      <el-select v-model="query.status" placeholder="全部状态" clearable style="width: 130px" @change="search">
        <el-option v-for="(v, k) in STATUS" :key="k" :label="v.label" :value="k" />
      </el-select>
      <div class="spacer" />
      <el-button v-perm="'course:system:create'" type="primary" icon="Plus" @click="open(null)">新建系统课程</el-button>
    </div>

    <el-table v-loading="loading" :data="rows" row-key="id">
      <el-table-column label="课程" min-width="220">
        <template #default="{ row }">
          <div class="course-cell">
            <img v-if="row.cover_url" :src="row.cover_url" class="cover" alt="" />
            <span v-else class="cover cover-text">{{ row.title.slice(0, 1) }}</span>
            <div class="meta">
              <div class="title">{{ row.title }}</div>
              <div class="sub">
                <span v-if="row.category">{{ row.category }}</span>
                <el-tag v-for="t in row.tags.slice(0, 3)" :key="t" size="small" round effect="plain">{{ t }}</el-tag>
              </div>
            </div>
          </div>
        </template>
      </el-table-column>
      <el-table-column label="状态" width="90">
        <template #default="{ row }">
          <el-tag :type="STATUS[row.status as CourseStatus].type" round>{{ STATUS[row.status as CourseStatus].label }}</el-tag>
        </template>
      </el-table-column>
      <el-table-column prop="lesson_count" label="课时" width="70" />
      <el-table-column prop="learner_count" label="学习人数" width="90" />
      <el-table-column label="更新时间" width="170">
        <template #default="{ row }">{{ fmt(row.updated_at) }}</template>
      </el-table-column>
      <el-table-column
        v-if="$perm(['course:system:update', 'course:system:publish', 'course:system:delete'])"
        label="操作"
        width="260"
        fixed="right"
      >
        <template #default="{ row }">
          <el-button v-perm="'course:system:update'" link type="primary" @click="editContent(row)">章节与课件</el-button>
          <el-button v-perm="'course:system:update'" link type="primary" @click="open(row)">信息</el-button>
          <template v-if="store.hasPerm('course:system:publish')">
            <el-button v-if="row.status !== 'published'" link type="success" @click="setStatus(row, 'published')">
              发布
            </el-button>
            <el-button v-else link type="warning" @click="setStatus(row, 'offline')">下架</el-button>
          </template>
          <el-button v-perm="'course:system:delete'" link type="danger" :disabled="!!row.learner_count" @click="remove(row)">
            删除
          </el-button>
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

    <el-dialog v-model="dialog" :title="editingId ? '课程信息' : '新建系统课程'" width="520px">
      <el-form ref="formRef" :model="form" label-width="80px">
        <el-form-item label="名称" prop="title" :rules="[{ required: true, message: '请输入课程名称' }]">
          <el-input v-model="form.title" maxlength="128" />
        </el-form-item>
        <el-form-item label="分类"><el-input v-model="form.category" placeholder="如：编程、数学、语言" /></el-form-item>
        <el-form-item label="标签"><el-input v-model="form.tagText" placeholder="用空格或逗号分隔" /></el-form-item>
        <el-form-item label="难度"><el-rate v-model="form.difficulty" /></el-form-item>
        <el-form-item label="简介">
          <el-input v-model="form.description" type="textarea" :rows="4" maxlength="5000" show-word-limit />
        </el-form-item>
      </el-form>
      <template #footer>
        <el-button @click="dialog = false">取消</el-button>
        <el-button type="primary" @click="save">{{ editingId ? '保存' : '创建并添加课件' }}</el-button>
      </template>
    </el-dialog>

    <ContentEditor v-if="editorCourse" v-model="editor" :course="editorCourse" @changed="load" />
  </div>
</template>

<style scoped>
.course-cell {
  display: flex;
  align-items: center;
  gap: 12px;
}
.cover {
  width: 44px;
  height: 44px;
  border-radius: 12px;
  object-fit: cover;
  flex: none;
}
.cover-text {
  display: grid;
  place-items: center;
  color: #fff;
  font-weight: 700;
  font-size: 18px;
  background: var(--kc-gradient);
}
.meta {
  min-width: 0;
}
.title {
  font-weight: 600;
}
.sub {
  display: flex;
  gap: 6px;
  align-items: center;
  margin-top: 4px;
  color: var(--kc-muted);
  font-size: 12px;
}
</style>
