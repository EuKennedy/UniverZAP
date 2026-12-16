<script setup>
import { useI18n } from 'vue-i18n';
import Switch from 'dashboard/components-next/switch/Switch.vue';

// UniverZAP: the simple list — Abertos, Pendentes, Fechados and Grupos, plus
// "Apenas não lidos" and "Mostrar todos" (with the agent to narrow to). Only
// the tabs are props; the parent owns what each one lists.
defineProps({
  tabs: { type: Array, required: true },
  activeKey: { type: String, required: true },
  agents: { type: Array, default: () => [] },
});

const emit = defineEmits(['select']);

const unreadOnly = defineModel('unreadOnly', { type: Boolean, default: false });
const showAll = defineModel('showAll', { type: Boolean, default: false });
const agentId = defineModel('agentId', { type: Number, default: null });

const { t } = useI18n();

const onAgentChange = event => {
  agentId.value = Number(event.target.value) || null;
};
</script>

<template>
  <div class="flex flex-col gap-2.5 px-3 pt-1 pb-3 border-b border-n-weak">
    <div class="flex items-center gap-1.5">
      <ul
        class="flex flex-wrap items-center flex-1 min-w-0 gap-1.5 mb-0 list-none"
      >
        <li v-for="tab in tabs" :key="tab.key">
          <button
            type="button"
            class="flex items-center gap-1.5 h-8 px-3 text-sm rounded-full border transition-colors"
            :class="
              tab.key === activeKey
                ? 'border-n-teal-7 bg-n-teal-3 text-n-teal-11 font-medium'
                : 'border-n-weak text-n-slate-11 hover:bg-n-alpha-1'
            "
            :aria-pressed="tab.key === activeKey"
            @click="emit('select', tab.key)"
          >
            {{ tab.label }}
            <span
              v-if="tab.count"
              class="flex items-center justify-center h-5 min-w-[20px] px-1.5 text-xs font-semibold rounded-full"
              :class="
                tab.key === 'pending'
                  ? 'bg-n-amber-9 text-n-slate-1'
                  : 'bg-n-teal-9 text-n-slate-1'
              "
            >
              {{ tab.count }}
            </span>
          </button>
        </li>
      </ul>
      <slot />
    </div>
    <div class="flex items-center justify-between gap-3">
      <label
        class="flex items-center gap-2 text-sm cursor-pointer select-none text-n-slate-12"
      >
        {{ t('CHAT_LIST.SIMPLE.UNREAD_ONLY') }}
        <Switch v-model="unreadOnly" />
      </label>
      <label
        class="flex items-center gap-2 text-sm cursor-pointer select-none text-n-slate-12"
      >
        {{ t('CHAT_LIST.SIMPLE.SHOW_ALL') }}
        <Switch v-model="showAll" />
      </label>
    </div>
    <select
      v-if="showAll"
      :value="agentId || ''"
      :aria-label="t('CHAT_LIST.SIMPLE.AGENT')"
      class="w-full h-8 px-2 !mb-0 text-sm rounded-lg border border-n-weak bg-n-solid-2 text-n-slate-12"
      @change="onAgentChange"
    >
      <option value="">{{ t('CHAT_LIST.SIMPLE.ALL_AGENTS') }}</option>
      <option v-for="agent in agents" :key="agent.id" :value="agent.id">
        {{ agent.available_name || agent.name }}
      </option>
    </select>
  </div>
</template>
