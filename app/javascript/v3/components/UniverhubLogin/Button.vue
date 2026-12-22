<script setup>
// Served from /public. Bound, so Vite does not try to bundle it (that breaks the build).
const mark = '/brand-assets/univerhub-mark.png';
</script>

<template>
  <a
    href="/univerhub/login"
    class="inline-flex items-center justify-center w-full px-4 py-3 rounded-md shadow-sm bg-n-background dark:bg-n-solid-3 ring-1 ring-inset ring-n-container dark:ring-n-container focus:outline-offset-0 hover:bg-n-alpha-2 dark:hover:bg-n-alpha-2"
  >
    <img :src="mark" alt="" class="size-5" />
    <span class="ml-2 text-base font-medium text-n-slate-12">
      {{ $t('LOGIN.OAUTH.UNIVERHUB_LOGIN') }}
    </span>
  </a>
</template>
