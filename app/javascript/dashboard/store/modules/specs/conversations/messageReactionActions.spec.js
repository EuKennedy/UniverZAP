import axios from 'axios';
import actions, {
  withTeamReaction,
} from '../../conversations/actions/messageReactionActions';
import types from '../../../mutation-types';

global.axios = axios;
vi.mock('axios');

const message = {
  id: 7,
  conversation_id: 3,
  content_attributes: {
    reactions: [
      { emoji: '❤️', from: 'contact', key: 'contact' },
      { emoji: '👍', from: 'team', key: 'team', name: 'Bruna' },
    ],
  },
};

describe('#withTeamReaction', () => {
  it('swaps our reaction and keeps the customer one', () => {
    const { reactions } = withTeamReaction(message, '🙏', {
      name: 'Ana',
    }).content_attributes;

    expect(reactions).toEqual([
      { emoji: '❤️', from: 'contact', key: 'contact' },
      { emoji: '🙏', from: 'team', key: 'team', name: 'Ana' },
    ]);
  });

  it('takes ours back with an empty emoji', () => {
    const { reactions } = withTeamReaction(message, '').content_attributes;

    expect(reactions).toEqual([
      { emoji: '❤️', from: 'contact', key: 'contact' },
    ]);
  });
});

describe('#reactToMessage', () => {
  const commit = vi.fn();
  const getters = {
    getConversationById: () => ({ id: 3, messages: [message] }),
  };
  const rootGetters = { getCurrentUser: { name: 'Ana' } };

  beforeEach(() => commit.mockClear());

  it('shows the reaction at once and then what the server stored', async () => {
    const stored = { ...message, id: 7 };
    axios.post.mockResolvedValue({ data: stored });

    await actions.reactToMessage(
      { commit, getters, rootGetters },
      { conversationId: 3, messageId: 7, emoji: '🙏' }
    );

    expect(commit.mock.calls[0][1].content_attributes.reactions).toHaveLength(
      2
    );
    expect(commit).toHaveBeenLastCalledWith(types.ADD_MESSAGE, stored);
  });

  it('rolls back when WhatsApp refuses it', async () => {
    axios.post.mockRejectedValue(new Error('refused'));

    await expect(
      actions.reactToMessage(
        { commit, getters, rootGetters },
        { conversationId: 3, messageId: 7, emoji: '🙏' }
      )
    ).rejects.toThrow('refused');
    expect(commit).toHaveBeenLastCalledWith(types.ADD_MESSAGE, message);
  });
});
