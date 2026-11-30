<script setup lang="ts">
import type { MenuNode } from '@/api/types'

defineOptions({ name: 'SideMenuItem' })

const props = defineProps<{ node: MenuNode; parentPath: string }>()

function full(path: string) {
  if (path.startsWith('/')) return path
  return `${props.parentPath.replace(/\/$/, '')}/${path}`
}

const visibleChildren = () => props.node.children.filter((c) => c.type !== 'button' && c.visible)
</script>

<template>
  <el-sub-menu v-if="node.type === 'dir'" :index="full(node.path)">
    <template #title>
      <el-icon v-if="node.icon"><component :is="node.icon" /></el-icon>
      <span>{{ node.name }}</span>
    </template>
    <SideMenuItem v-for="c in visibleChildren()" :key="c.id" :node="c" :parent-path="full(node.path)" />
  </el-sub-menu>
  <el-menu-item v-else :index="full(node.path)">
    <el-icon v-if="node.icon"><component :is="node.icon" /></el-icon>
    <template #title>{{ node.name }}</template>
  </el-menu-item>
</template>
