<script setup lang="ts">
import { onMounted, reactive, ref } from 'vue'
import { logApi } from '@/api'
import type { OperLogRow } from '@/api/types'

const rows = ref<OperLogRow[]>([])
const total = ref(0)
const loading = ref(false)
const query = reactive({ page: 1, size: 20, username: '', perms: '' })

async function load() {
  loading.value = true
  try {
    const r = await logApi.list({ ...query, username: query.username || undefined, perms: query.perms || undefined })
    rows.value = r.items
    total.value = r.total
  } finally {
    loading.value = false
  }
}

onMounted(load)
</script>

<template>
  <div class="kc-card">
    <div class="kc-toolbar">
      <el-input v-model="query.username" placeholder="操作人" clearable style="width: 160px" @change="load" />
      <el-input v-model="query.perms" placeholder="权限标识" clearable style="width: 200px" @change="load" />
      <div class="spacer" />
      <span class="hint">只记录写操作，不记录请求内容</span>
    </div>
    <el-table v-loading="loading" :data="rows" row-key="id">
      <el-table-column label="时间" min-width="170">
        <template #default="{ row }">{{ new Date(row.created_at).toLocaleString() }}</template>
      </el-table-column>
      <el-table-column prop="username" label="操作人" min-width="110" />
      <el-table-column prop="perms" label="权限标识" min-width="170" />
      <el-table-column label="请求" min-width="220">
        <template #default="{ row }"><code>{{ row.method }} {{ row.path }}</code></template>
      </el-table-column>
      <el-table-column label="结果" width="80">
        <template #default="{ row }">
          <el-tag :type="row.status_code < 400 ? 'success' : 'danger'" size="small" round>{{ row.status_code }}</el-tag>
        </template>
      </el-table-column>
      <el-table-column prop="cost_ms" label="耗时(ms)" width="90" />
      <el-table-column prop="ip" label="IP" min-width="120" />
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
  </div>
</template>

<style scoped>
.hint {
  color: var(--kc-muted);
  font-size: 13px;
}
code {
  font-size: 12px;
}
</style>
