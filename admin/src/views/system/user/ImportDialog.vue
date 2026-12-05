<script setup lang="ts">
// Excel 批量导入账号：下载模板 → 选文件 → 检查（逐行看会怎么处理）→ 确认导入
import { ElMessage, type UploadFile } from 'element-plus'
import { computed, ref } from 'vue'
import { userApi } from '@/api'
import type { ImportResult, ImportRow } from '@/api/types'

const props = defineProps<{ inSchool: boolean; school: string }>()
const visible = defineModel<boolean>({ required: true })
const emit = defineEmits<{ done: [] }>()

const file = ref<File | null>(null)
const defaultPassword = ref('')
const result = ref<ImportResult | null>(null)
const checking = ref(false)
const importing = ref(false)
const onlyProblems = ref(false)

const ACTION: Record<ImportRow['action'], { label: string; type: 'success' | 'primary' | 'info' | 'danger' }> = {
  create: { label: '新建', type: 'success' },
  join: { label: '加入本校', type: 'primary' },
  skip: { label: '跳过', type: 'info' },
  error: { label: '有错误', type: 'danger' },
}

const toImport = computed(() => (result.value ? result.value.summary.create + result.value.summary.join : 0))
const shown = computed(() =>
  (result.value?.rows ?? []).filter((r) => !onlyProblems.value || r.action === 'error' || r.action === 'skip'),
)

function reset() {
  file.value = null
  result.value = null
  onlyProblems.value = false
}

function onPick(f: UploadFile) {
  file.value = f.raw ?? null
  result.value = null
}

function randomPassword() {
  // 8 位：字母 + 数字，去掉容易看错的 0 O 1 l I
  const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz23456789'
  const buf = new Uint32Array(8)
  crypto.getRandomValues(buf)
  defaultPassword.value = Array.from(buf, (n) => chars[n % chars.length]).join('')
}

async function check() {
  if (!file.value) return ElMessage.warning('请先选择 Excel 文件')
  checking.value = true
  try {
    result.value = await userApi.importExcel(file.value, defaultPassword.value.trim(), true)
    onlyProblems.value = result.value.summary.error > 0
  } finally {
    checking.value = false
  }
}

async function confirmImport() {
  if (!file.value) return
  importing.value = true
  try {
    const r = await userApi.importExcel(file.value, defaultPassword.value.trim(), false)
    result.value = r
    onlyProblems.value = false // 导入完看全部结果
    const s = r.summary
    ElMessage.success(
      `导入完成：新建 ${s.create} 个${s.join ? `，加入本校 ${s.join} 个` : ''}${s.error ? `，${s.error} 行未导入` : ''}`,
    )
    emit('done')
  } finally {
    importing.value = false
  }
}
</script>

<template>
  <el-dialog v-model="visible" :title="inSchool ? `批量导入${school}成员` : '批量导入账号'" width="min(860px, 96vw)" @closed="reset">
    <ol class="steps">
      <li>
        <el-button link type="primary" icon="Download" @click="userApi.importTemplate()">下载导入模板</el-button>
        ，按模板填好用户名、姓名、角色{{ inSchool ? '、学号 / 工号' : '' }}（用户名可以直接用学号、工号）。
      </li>
      <li>
        初始密码：表格里没填的统一用
        <el-input v-model="defaultPassword" placeholder="8-64 位" style="width: 180px" class="pwd" />
        <el-button link type="primary" @click="randomPassword">随机生成</el-button>
        <div class="muted">导入的新账号第一次登录必须先改密码。请把用户名和初始密码告诉对方。</div>
      </li>
      <li>
        <el-upload
          :auto-upload="false"
          :show-file-list="false"
          accept=".xlsx"
          :on-change="onPick"
          class="picker"
        >
          <el-button icon="Upload">{{ file ? '换一个文件' : '选择 Excel 文件' }}</el-button>
        </el-upload>
        <span v-if="file" class="fname">{{ file.name }}</span>
        <el-button type="primary" :disabled="!file" :loading="checking" class="check" @click="check">检查</el-button>
      </li>
    </ol>

    <template v-if="result">
      <div class="summary">
        <el-tag type="success" round>新建 {{ result.summary.create }}</el-tag>
        <el-tag v-if="inSchool" type="primary" round>加入本校 {{ result.summary.join }}</el-tag>
        <el-tag type="info" round>跳过 {{ result.summary.skip }}</el-tag>
        <el-tag type="danger" round>有错误 {{ result.summary.error }}</el-tag>
        <span class="spacer" />
        <el-checkbox v-model="onlyProblems">只看有问题的行</el-checkbox>
      </div>
      <el-table :data="shown" max-height="360" size="small" row-key="row">
        <el-table-column prop="row" label="行" width="56" />
        <el-table-column prop="username" label="用户名" min-width="120" />
        <el-table-column prop="nickname" label="姓名" min-width="90" />
        <el-table-column prop="role" label="角色" min-width="100" />
        <el-table-column v-if="inSchool" prop="remark" label="学号 / 工号" min-width="100" />
        <el-table-column label="处理" width="96">
          <template #default="{ row }">
            <el-tag :type="ACTION[row.action as ImportRow['action']].type" size="small">
              {{ ACTION[row.action as ImportRow['action']].label }}
            </el-tag>
          </template>
        </el-table-column>
        <el-table-column prop="message" label="说明" min-width="200" show-overflow-tooltip />
      </el-table>
      <p v-if="!result.done && result.summary.error" class="muted">
        有错误的行不会导入；也可以改好表格后重新选择文件再检查。
      </p>
    </template>

    <template #footer>
      <el-button @click="visible = false">{{ result?.done ? '关闭' : '取消' }}</el-button>
      <el-button
        v-if="result && !result.done"
        type="primary"
        :disabled="!toImport"
        :loading="importing"
        @click="confirmImport"
      >
        确认导入 {{ toImport }} 个
      </el-button>
    </template>
  </el-dialog>
</template>

<style scoped>
.steps {
  margin: 0 0 12px;
  padding-left: 20px;
  line-height: 2.2;
}
.pwd {
  margin: 0 6px;
}
.picker {
  display: inline-block;
  vertical-align: middle;
}
.fname {
  margin: 0 10px;
}
.check {
  margin-left: 6px;
}
.muted {
  color: var(--kc-muted);
  font-size: 12px;
  line-height: 1.6;
}
.summary {
  display: flex;
  align-items: center;
  gap: 8px;
  margin-bottom: 8px;
}
.spacer {
  flex: 1;
}
</style>
