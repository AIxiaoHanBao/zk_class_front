<template>
  <el-result icon="info" title="页面不存在" sub-title="可能没有访问权限，或菜单配置的组件路径不正确">
    <template #extra>
      <el-button type="primary" @click="$router.replace('/')">返回首页</el-button>
    </template>
  </el-result>
</template>
