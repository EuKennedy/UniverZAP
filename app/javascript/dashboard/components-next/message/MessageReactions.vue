<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';

// Reactions sit on the bottom edge of the bubble, like on WhatsApp: one pill
// per emoji, with who reacted on hover. Ours (the business number) is tinted
// and taking it back is one click; clicking someone else's adds the same one.
const props = defineProps({
  reactions: { type: Array, required: true },
  canReact: { type: Boolean, default: false },
});

const emit = defineEmits(['react']);

const { t } = useI18n();

const groups = computed(() => {
  const byEmoji = new Map();
  props.reactions.forEach(({ emoji, from, name }) => {
    if (!emoji) return;
    const group = byEmoji.get(emoji) || { emoji, names: [], mine: false };
    const isOurs = from === 'team';
    group.mine = group.mine || isOurs;
    const ourName = name
      ? t('CONVERSATION.REACTIONS.TEAM_AGENT', { name })
      : t('CONVERSATION.REACTIONS.TEAM');
    group.names.push(
      isOurs ? ourName : name || t('CONVERSATION.REACTIONS.CUSTOMER')
    );
    byEmoji.set(emoji, group);
  });
  return [...byEmoji.values()];
});

const tooltipFor = group => {
  const names = group.names.join(', ');
  if (!props.canReact) return names;
  const hint = group.mine
    ? t('CONVERSATION.REACTIONS.REMOVE_HINT')
    : t('CONVERSATION.REACTIONS.SAME_HINT');
  return `${names} · ${hint}`;
};

const toggle = group => {
  if (!props.canReact) return;
  emit('react', group.mine ? '' : group.emoji);
};
</script>

<template>
  <div class="flex flex-wrap gap-1">
    <button
      v-for="group in groups"
      :key="group.emoji"
      v-tooltip.top="tooltipFor(group)"
      type="button"
      class="inline-flex items-center gap-1 h-6 px-1.5 rounded-full text-sm leading-none shadow-sm outline outline-1 transition-transform duration-150 motion-safe:hover:scale-110 motion-safe:active:scale-95"
      :class="[
        group.mine
          ? 'bg-n-teal-3 outline-n-teal-8'
          : 'bg-n-solid-2 outline-n-weak',
        canReact ? 'cursor-pointer' : 'cursor-default',
      ]"
      :aria-label="tooltipFor(group)"
      @click.stop="toggle(group)"
    >
      <span class="text-base leading-none">{{ group.emoji }}</span>
      <span
        v-if="group.names.length > 1"
        class="text-xs font-medium tabular-nums text-n-slate-11"
      >
        {{ group.names.length }}
      </span>
    </button>
  </div>
</template>
