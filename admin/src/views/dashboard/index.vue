<script setup lang="ts">
import { computed } from 'vue'
import { useUserStore } from '@/stores/user'

const store = useUserStore()
const me = computed(() => store.me)
const gb = (b: number) => `${Math.round(b / 1024 ** 3)} GB`
</script>

<template>
  <div v-if="me" class="grid">
    <div class="kc-card hello">
      <h2>你好，{{ store.displayName }}</h2>
      <p>角色：{{ me.roles.join('、') || '无' }}　数据范围：{{ me.data_scope }}　区域：{{ me.user.region }}</p>
    </div>
    <div class="kc-card stat">
      <span class="label">会员档位</span>
      <span class="value">{{ me.membership.name }}</span>
      <span class="sub">存储 {{ gb(me.membership.storage_quota_bytes) }}</span>
    </div>
    <div class="kc-card stat">
      <span class="label">本月 AI 点数（{{ me.ai_quota.period }}）</span>
      <span class="value">{{ me.ai_quota.remaining }}</span>
      <span class="sub">已用 {{ me.ai_quota.used }} / {{ me.ai_quota.granted + me.ai_quota.bonus }}</span>
    </div>
    <div class="kc-card stat">
      <span class="label">权限标识</span>
      <span class="value">{{ me.perms.includes('*:*:*') ? '全部' : me.perms.length }}</span>
      <span class="sub">由角色菜单决定</span>
    </div>
    <div class="kc-card todo">
      <h3>后续模块</h3>
      <p>课程库、用户画像、推荐推送、会员兑换码、教师与班级将在 M1–M3 阶段加入，菜单可在「菜单管理」中配置。</p>
    </div>
  </div>
</template>

<style scoped>
.grid {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(220px, 1fr));
  gap: 16px;
}
.hello,
.todo {
  grid-column: 1 / -1;
}
h2,
h3 {
  margin: 0 0 8px;
}
p {
  margin: 0;
  color: var(--kc-muted);
}
.stat {
  display: flex;
  flex-direction: column;
  gap: 6px;
}
.label,
.sub {
  color: var(--kc-muted);
  font-size: 13px;
}
.value {
  font-size: 28px;
  font-weight: 600;
  color: var(--kc-primary);
}
</style>
