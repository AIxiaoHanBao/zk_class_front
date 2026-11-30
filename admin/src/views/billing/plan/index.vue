<script setup lang="ts">
import { ElMessage } from 'element-plus'
import { onMounted, reactive, ref } from 'vue'
import { billingApi } from '@/api'
import type { PlanRow } from '@/api/types'

const GB = 1024 ** 3
const rows = ref<PlanRow[]>([])
const loading = ref(false)

async function load() {
  loading.value = true
  try {
    rows.value = await billingApi.plans()
  } finally {
    loading.value = false
  }
}

const dialog = ref(false)
const editing = ref<PlanRow | null>(null)
const form = reactive({
  name: '',
  storage_gb: 0,
  max_file_gb: 2,
  monthly_ai_points: 0,
  max_video_minutes: null as number | null,
  unlimited_video: false,
})

function open(p: PlanRow) {
  editing.value = p
  Object.assign(form, {
    name: p.name,
    storage_gb: Math.round(p.storage_quota_bytes / GB),
    max_file_gb: Math.round(p.max_file_bytes / GB),
    monthly_ai_points: p.monthly_ai_points,
    max_video_minutes: p.max_video_minutes,
    unlimited_video: p.max_video_minutes === null,
  })
  dialog.value = true
}

async function save() {
  await billingApi.updatePlan(editing.value!.id, {
    name: form.name,
    storage_quota_bytes: form.storage_gb * GB,
    max_file_bytes: form.max_file_gb * GB,
    monthly_ai_points: form.monthly_ai_points,
    max_video_minutes: form.unlimited_video ? null : form.max_video_minutes,
  })
  ElMessage.success('已保存')
  dialog.value = false
  load()
}

onMounted(load)
</script>

<template>
  <div class="kc-card">
    <div class="kc-toolbar">
      <span class="hint">VIP 通过兑换码开通（M3 阶段实现）；修改后的点数从下个月开始发放。</span>
    </div>
    <el-table v-loading="loading" :data="rows" row-key="id">
      <el-table-column prop="name" label="档位" min-width="100">
        <template #default="{ row }">
          {{ row.name }} <el-tag v-if="row.is_default" size="small" round>默认</el-tag>
        </template>
      </el-table-column>
      <el-table-column prop="code" label="编码" width="90" />
      <el-table-column label="存储空间" min-width="100">
        <template #default="{ row }">{{ Math.round(row.storage_quota_bytes / GB) }} GB</template>
      </el-table-column>
      <el-table-column label="单文件上限" min-width="100">
        <template #default="{ row }">{{ Math.round(row.max_file_bytes / GB) }} GB</template>
      </el-table-column>
      <el-table-column prop="monthly_ai_points" label="每月 AI 点数" min-width="110" />
      <el-table-column label="单次视频时长" min-width="110">
        <template #default="{ row }">{{ row.max_video_minutes === null ? '不限' : `${row.max_video_minutes} 分钟` }}</template>
      </el-table-column>
      <el-table-column v-if="$perm('system:plan:update')" label="操作" width="90" fixed="right">
        <template #default="{ row }">
          <el-button v-perm="'system:plan:update'" link type="primary" @click="open(row)">编辑</el-button>
        </template>
      </el-table-column>
    </el-table>

    <el-dialog v-model="dialog" :title="`编辑档位：${editing?.name}`" width="460px">
      <el-form label-width="110px">
        <el-form-item label="名称"><el-input v-model="form.name" /></el-form-item>
        <el-form-item label="存储空间(GB)"><el-input-number v-model="form.storage_gb" :min="0" /></el-form-item>
        <el-form-item label="单文件上限(GB)"><el-input-number v-model="form.max_file_gb" :min="0" /></el-form-item>
        <el-form-item label="每月 AI 点数"><el-input-number v-model="form.monthly_ai_points" :min="0" :step="50" /></el-form-item>
        <el-form-item label="视频时长(分钟)">
          <el-input-number v-model="form.max_video_minutes" :min="1" :disabled="form.unlimited_video" />
          <el-checkbox v-model="form.unlimited_video" style="margin-left: 12px">不限</el-checkbox>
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
</style>
