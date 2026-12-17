# O atendente reage a uma mensagem (❤️, 👍…) e a reação chega no WhatsApp do
# cliente; emoji vazio tira a reação. Vale para o WhatsApp oficial (Cloud API),
# para a ponte WAHA (caixa de API criada pelo app Chatwoot da WAHA) e para o
# canal WhatsApp com provedor WAHA.
#
# Só grava depois que o WhatsApp aceitou: o que a tela mostra é o que o cliente
# vê no celular.
class Messages::SendReactionService
  class Error < StandardError; end

  pattr_initialize [:message!, :emoji!, :user!]

  def perform
    raise Error, I18n.t('errors.messages.reactions.not_allowed') unless reactable?

    deliver
    Messages::ReactionService.new(message: message, emoji: emoji, from: Messages::ReactionService::TEAM, user: user).perform
  end

  private

  def reactable?
    reactable_message? && (emoji.empty? || single_emoji?)
  end

  def reactable_message?
    return false if message.private? || message.failed? || message.content_attributes['deleted'].present?

    message.incoming? || message.outgoing? || message.template?
  end

  # Um emoji só (um grafema, com tom de pele e afins); vazio tira a reação.
  def single_emoji?
    emoji.grapheme_clusters.one? && !emoji.ascii_only?
  end

  def deliver
    channel = message.inbox.channel
    if channel.is_a?(Channel::Whatsapp)
      channel.send_reaction(message.conversation.contact_inbox.source_id, provider_message_id, emoji)
    elsif channel.try(:waha_bridge?)
      deliver_through_waha_bridge
    else
      raise Error, I18n.t('errors.messages.reactions.not_allowed')
    end
  rescue Whatsapp::WahaSessionService::WahaError, Whatsapp::Providers::CloudReaction::Refused => e
    Rails.logger.error("[Reaction] message=#{message.id} #{e.message}")
    raise Error, I18n.t('errors.messages.reactions.send_failed')
  end

  def deliver_through_waha_bridge
    _inbox, session = Whatsapp::WahaInboxResolver.new(message.account).resolve!(message.inbox_id)
    whatsapp_id = Whatsapp::WahaMessageLocator.new(message: message, session: session).perform
    raise Error, I18n.t('errors.messages.reactions.not_found') if whatsapp_id.blank?

    session.send_reaction(message_id: whatsapp_id, emoji: emoji)
  end

  def provider_message_id
    message.source_id.presence || raise(Error, I18n.t('errors.messages.reactions.not_found'))
  end
end
