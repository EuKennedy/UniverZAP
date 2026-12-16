<script setup>
import { useI18n } from 'vue-i18n';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import {
  DropdownContainer,
  DropdownBody,
} from 'dashboard/components-next/dropdown-menu/base';

// UniverZAP: each agent picks what the conversation list shows. Saved in
// their own ui_settings, so it follows them to any computer.
defineProps({
  options: { type: Array, required: true },
});

const emit = defineEmits(['change']);

const { t } = useI18n();
</script>

<template>
  <DropdownContainer>
    <template #trigger="{ toggle }">
      <button
        type="button"
        class="flex items-center justify-center rounded-lg size-8 shrink-0 text-n-slate-11 hover:bg-n-alpha-2 hover:text-n-slate-12"
        :aria-label="t('CHAT_LIST.DISPLAY.TITLE')"
        :title="t('CHAT_LIST.DISPLAY.TITLE')"
        @click="toggle"
      >
        <span class="i-lucide-sliders-horizontal size-4" />
      </button>
    </template>
    <DropdownBody class="top-9 ltr:right-0 rtl:left-0 z-50 w-72" strong>
      <div class="flex flex-col gap-1 p-1">
        <span class="px-2 pt-1 pb-2 text-xs font-semibold text-n-slate-11">
          {{ t('CHAT_LIST.DISPLAY.TITLE') }}
        </span>
        <label
          v-for="option in options"
          :key="option.key"
          class="flex items-center gap-3 px-2 py-2 rounded-lg cursor-pointer hover:bg-n-alpha-1"
        >
          <span class="flex flex-col flex-1 min-w-0 gap-0.5">
            <span class="text-sm text-n-slate-12">{{ option.label }}</span>
            <span v-if="option.hint" class="text-xs text-n-slate-10">
              {{ option.hint }}
            </span>
          </span>
          <Switch
            :model-value="option.value"
            @update:model-value="value => emit('change', option.key, value)"
          />
        </label>
      </div>
    </DropdownBody>
  </DropdownContainer>
</template>
