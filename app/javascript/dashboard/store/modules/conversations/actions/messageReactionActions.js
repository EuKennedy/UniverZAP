import types from '../../../mutation-types';
import MessageApi from '../../../../api/inbox/message';

// The business number holds one reaction per message, like on the phone: ours
// replaces the previous one, and an empty emoji takes it back.
export const withTeamReaction = (message, emoji, user) => {
  const others = (message.content_attributes?.reactions || []).filter(
    reaction => reaction.from !== 'team'
  );
  const ours = { emoji, from: 'team', key: 'team', name: user?.name };
  return {
    ...message,
    content_attributes: {
      ...message.content_attributes,
      reactions: emoji ? [...others, ours] : others,
    },
  };
};

export default {
  // Shows at once and rolls back if WhatsApp refuses it; the answer (and the
  // message.updated event) brings what was really stored.
  async reactToMessage(
    { commit, getters, rootGetters },
    { conversationId, messageId, emoji }
  ) {
    const chat = getters.getConversationById(conversationId);
    const message = chat?.messages?.find(item => item.id === messageId);
    if (message) {
      commit(
        types.ADD_MESSAGE,
        withTeamReaction(message, emoji, rootGetters.getCurrentUser)
      );
    }
    try {
      const { data } = await MessageApi.react(conversationId, messageId, emoji);
      commit(types.ADD_MESSAGE, data);
    } catch (error) {
      if (message) commit(types.ADD_MESSAGE, message);
      throw error;
    }
  },
};
