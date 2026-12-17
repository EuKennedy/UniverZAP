<script setup>
import { ref, defineAsyncComponent } from 'vue';
import { useI18n } from 'vue-i18n';
import { vOnClickOutside } from '@vueuse/components';
import { QUICK_REACTIONS } from './constants';

// The smiley that shows beside a bubble on hover. Opens the WhatsApp row of
// quick reactions; "+" opens every emoji.
const props = defineProps({
  // Which side of the bubble the button sits on, so the row opens inwards.
  align: { type: String, default: 'start' },
  current: { type: String, default: '' },
});

const emit = defineEmits(['react']);

const EmojiInput = defineAsyncComponent(
  () => import('shared/components/emoji/EmojiInput.vue')
);

const { t } = useI18n();
const isOpen = ref(false);
const isFullPickerOpen = ref(false);

const close = () => {
  isOpen.value = false;
  isFullPickerOpen.value = false;
};

// Picking the reaction we already have takes it back, like on the phone.
const pick = emoji => {
  emit('react', emoji === props.current ? '' : emoji);
  close();
};
</script>

<template>
  <!-- Positioned by the bubble (absolute beside it), which anchors the row. -->
  <div v-on-click-outside="close">
    <button
      type="button"
      class="grid place-items-center size-7 rounded-full text-n-slate-11 bg-n-solid-2 shadow-sm outline outline-1 outline-n-weak transition-[opacity,transform] duration-150 hover:text-n-slate-12 motion-safe:hover:scale-110 focus-visible:opacity-100"
      :class="
        isOpen ? 'opacity-100' : 'opacity-0 group-hover/bubble:opacity-100'
      "
      :aria-label="t('CONVERSATION.REACTIONS.ADD')"
      :aria-expanded="isOpen"
      @click.stop="isOpen = !isOpen"
    >
      <span class="i-lucide-smile-plus size-4" />
    </button>
    <Transition
      enter-active-class="transition duration-150 ease-out"
      enter-from-class="opacity-0 translate-y-1 scale-95"
      leave-active-class="transition duration-100 ease-in"
      leave-to-class="opacity-0 scale-95"
    >
      <div
        v-if="isOpen"
        role="menu"
        class="absolute bottom-full mb-2 z-30 flex items-center gap-0.5 p-1 rounded-full bg-n-solid-2 shadow-lg outline outline-1 outline-n-weak"
        :class="
          align === 'end' ? 'ltr:right-0 rtl:left-0' : 'ltr:left-0 rtl:right-0'
        "
      >
        <button
          v-for="emoji in QUICK_REACTIONS"
          :key="emoji"
          type="button"
          role="menuitem"
          class="grid place-items-center size-9 rounded-full text-xl leading-none transition-transform duration-150 hover:bg-n-alpha-2 motion-safe:hover:scale-125 motion-safe:active:scale-95"
          :class="{ 'bg-n-teal-3': emoji === current }"
          @click.stop="pick(emoji)"
        >
          {{ emoji }}
        </button>
        <button
          type="button"
          role="menuitem"
          class="grid place-items-center size-9 rounded-full text-n-slate-11 hover:bg-n-alpha-2 hover:text-n-slate-12"
          :aria-label="t('CONVERSATION.REACTIONS.MORE')"
          @click.stop="isFullPickerOpen = !isFullPickerOpen"
        >
          <span class="i-lucide-plus size-4" />
        </button>
        <EmojiInput
          v-if="isFullPickerOpen"
          class="!top-auto !bottom-full mb-2"
          :class="
            align === 'end'
              ? 'ltr:!right-0 rtl:!left-0'
              : 'ltr:!left-0 rtl:!right-0'
          "
          :on-click="pick"
        />
      </div>
    </Transition>
  </div>
</template>
