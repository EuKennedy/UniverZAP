# A ponte WAHA entrega a reação do WhatsApp como mensagem de texto respondendo
# à mensagem reagida: "*Reagiu com* ❤️" (ou "*Reação removida*"). Gravada como
# mensagem comum, ela passava a vez para o cliente, reabria conversa encerrada,
# acionava robô e saudação, e deixava a conversa em "Aguardando" por um ❤️.
#
# Aqui ela vira reação na mensagem original (ver Messages::ReactionService). A
# linha continua existindo porque a WAHA guarda o id dela, mas nasce como
# atividade marcada `is_reaction`, que a tela não mostra e que não mexe em nada.
module WahaReaction
  extend ActiveSupport::Concern

  ADDED = /\A\*(?:Reagiu com|Reacted)\*\s+(.+)\z/
  REMOVED = /\A\*(?:Reação removida|Reaction removed)\*\z/
  # Linhas que a WAHA põe antes do texto: "*📱 Enviado do WhatsApp*" no que
  # saiu do celular, "👥 *Fulana (id)*" em grupo e a etiqueta entre crases.
  HEADER = /\A(?:\*?📱|👥|`)/
  PARTICIPANT = /\A👥 \*(.+)\*\z/

  included do
    before_create :mark_waha_reaction
  end

  def reaction?
    content_attributes['is_reaction'].present?
  end

  private

  def mark_waha_reaction
    return unless waha_reaction_candidate?

    reaction = waha_reaction
    return if reaction.nil?

    self.content_attributes = content_attributes.merge('is_reaction' => true, 'reaction' => reaction)
    self.message_type = :activity
  end

  def waha_reaction_candidate?
    in_reply_to.present? && (incoming? || outgoing?) && inbox&.channel.try(:waha_bridge?)
  end

  def waha_reaction
    lines = content.to_s.strip.lines.map(&:strip).compact_blank
    last = lines.pop.to_s
    return unless lines.all? { |line| line.match?(HEADER) }

    emoji = last[ADDED, 1] || (last.match?(REMOVED) ? '' : nil)
    return if emoji.nil?

    { 'emoji' => emoji }.merge(waha_reactor(lines))
  end

  # Do nosso lado é o número da caixa: um só participante, como no celular.
  # Em grupo, cada participante tem a sua reação.
  def waha_reactor(lines)
    return { 'from' => Messages::ReactionService::TEAM } if outgoing?

    participant = lines.filter_map { |line| line[PARTICIPANT, 1] }.first
    return { 'from' => Messages::ReactionService::CONTACT } if participant.nil?

    name, id = participant.match(/\A(.*?)\s*\(([^()]+)\)\z/)&.captures
    { 'from' => Messages::ReactionService::CONTACT, 'key' => id || participant, 'name' => name.presence || participant }
  end

  def apply_waha_reaction
    target = conversation.messages.find_by(id: in_reply_to)
    return if target.nil?

    reaction = content_attributes['reaction']
    Messages::ReactionService.new(
      message: target, emoji: reaction['emoji'], from: reaction['from'], key: reaction['key'], name: reaction['name']
    ).perform
  end
end
