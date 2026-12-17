# Reação do WhatsApp (❤️, 👍…) mora na mensagem reagida, em
# content_attributes['reactions'], e não vira mensagem nova: como no celular,
# ela não muda de quem é a vez, não reabre conversa e não chama robô.
#
# Cada participante tem uma reação por mensagem. Do nosso lado o participante é
# o número da caixa (TEAM): quando dois atendentes reagem, a segunda troca a
# primeira, que é o que o cliente vê. Emoji vazio tira a reação.
#
# Grava sem callbacks e avisa só a tela (MESSAGE_REACTED): um message_updated
# iria para webhooks e para a ponte WAHA, que reenvia mensagem com erro gravado.
class Messages::ReactionService
  TEAM = 'team'.freeze
  CONTACT = 'contact'.freeze

  pattr_initialize [:message!, :emoji!, :from!, :key, :name, :user]

  def perform
    # with_lock reloads first, so a reaction that arrived meanwhile is kept.
    message.with_lock { store(updated_reactions) }
    Rails.configuration.dispatcher.dispatch(Events::Types::MESSAGE_REACTED, Time.zone.now, message: message)
    message
  end

  private

  def updated_reactions
    others = Array(message.content_attributes['reactions']).reject { |reaction| reaction['key'] == reactor_key }
    emoji.present? ? others + [entry] : others
  end

  def store(reactions)
    message.content_attributes = message.content_attributes.merge('reactions' => reactions)
    message.update_columns(content_attributes: message.content_attributes) # rubocop:disable Rails/SkipsModelValidations
  end

  def reactor_key
    key.presence || from
  end

  def entry
    { 'emoji' => emoji, 'from' => from, 'key' => reactor_key, 'name' => name.presence || user&.name, 'user_id' => user&.id,
      'at' => Time.current.to_i }.compact
  end
end
