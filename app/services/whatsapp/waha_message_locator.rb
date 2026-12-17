# Acha o id do WhatsApp de uma mensagem de caixa da ponte WAHA.
#
# O par "mensagem do Chatwoot <-> mensagem do WhatsApp" fica no banco do app
# Chatwoot da WAHA, não no nosso: só o que o UniverZAP manda direto pela WAHA
# (disparo, agendada) guarda o id em `source_id`. Para o resto, procura no
# próprio chat da WAHA a mensagem do mesmo lado (nossa ou do contato) com a
# hora mais próxima da nossa; no empate, ganha a de texto igual.
class Whatsapp::WahaMessageLocator
  WINDOW = 3.minutes
  SERIALIZED_ID = /\A(?:true|false)_/
  CHAT_ATTRIBUTES = %w[waha_whatsapp_chat_id waha_whatsapp_jid waha_whatsapp_lid].freeze
  # Cabeçalhos que a ponte põe no texto e formatação que muda de um lado para o
  # outro (*negrito* do WhatsApp vira **negrito** aqui).
  HEADER_LINE = /^\s*(?:\*?📱|👥|`).*$/
  FORMATTING = /[*_~`\s]/

  pattr_initialize [:message!, :session!]

  def perform
    return message.source_id if message.source_id.to_s.match?(SERIALIZED_ID)
    return if chat_id.blank?

    candidates.min_by { |candidate| [same_text?(candidate) ? 0 : 1, (candidate['timestamp'].to_i - sent_at).abs] }&.dig('id')
  end

  private

  def sent_at
    @sent_at ||= message.created_at.to_i
  end

  def candidates
    session.chat_messages(chat_id: chat_id, from: sent_at - WINDOW.to_i, to: sent_at + WINDOW.to_i, from_me: !message.incoming?)
  end

  def chat_id
    @chat_id ||= message.conversation.contact&.custom_attributes.to_h.values_at(*CHAT_ATTRIBUTES).compact_blank.first
  end

  def same_text?(candidate)
    normalized(candidate['body']) == normalized(message.content)
  end

  def normalized(text)
    text.to_s.gsub(HEADER_LINE, '').gsub(FORMATTING, '')
  end
end
