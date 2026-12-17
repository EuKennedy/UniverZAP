# Mensagens de um chat e reação, endpoints do WAHA Core.
# Docs: https://waha.devlike.pro/docs/how-to/receive-messages/#get-messages
#       https://waha.devlike.pro/docs/how-to/send-messages/#reaction
#
# Módulo à parte pelo mesmo motivo de WahaProfileApi: usa o `request` de
# WahaSessionService sem empurrar aquela classe além do ClassLength.
module Whatsapp::WahaMessagesApi
  # O chat vai na URL: só passa id de WhatsApp de verdade, nunca um caminho.
  CHAT_ID_FORMAT = /\A[\w.+-]+@(?:c\.us|lid|g\.us|s\.whatsapp\.net)\z/

  # `message_id` é o id serializado da WAHA ("true_5511…@c.us_3EB0…"); emoji
  # vazio tira a reação.
  def send_reaction(message_id:, emoji:)
    request(:put, '/api/reaction', body: { session: @session_name, messageId: message_id, reaction: emoji })
  end

  # Mensagens de um lado do chat (nossas ou do contato) entre dois instantes,
  # em segundos, sem baixar mídia.
  def chat_messages(chat_id:, from:, to:, from_me:)
    return [] unless chat_id.to_s.match?(CHAT_ID_FORMAT)

    query = { 'limit' => 50, 'downloadMedia' => false, 'filter.timestamp.gte' => from, 'filter.timestamp.lte' => to,
              'filter.fromMe' => from_me }.to_query
    Array(request(:get, "/api/#{@session_name}/chats/#{chat_id}/messages?#{query}"))
  end
end
