# Volta para a fila quem falhou por um problema da conta que já foi resolvido —
# hoje, a forma de pagamento da conta na Meta (131042). Com o cartão corrigido
# essas mensagens saem; as outras falhas (número sem WhatsApp, bloqueio) dariam
# erro de novo e ficam como estão.
#
# A mensagem que falhou continua na conversa; a nova sai pelo disparo normal,
# com a mesma proteção e o mesmo limite da Meta.
class Broadcasts::RetryService
  RETRYABLE_ERRORS = %w[131042].freeze
  SENT = %w[sent delivered read].freeze

  # content_attributes é gravado como texto JSON dentro da coluna json (store
  # com coder JSON), então o operador ->> não enxerga as chaves: busca no texto.
  def self.retryable(broadcast)
    conditions = RETRYABLE_ERRORS.map { 'messages.content_attributes::text LIKE ?' }.join(' OR ')
    broadcast.broadcast_recipients.where(status: SENT).joins(:message)
             .where(messages: { status: Message.statuses['failed'] })
             .where(conditions, *RETRYABLE_ERRORS.map { |code| "%#{code}%" })
  end

  def initialize(broadcast)
    @broadcast = broadcast
  end

  # Quantos voltaram para a fila.
  def perform
    ids = self.class.retryable(@broadcast).pluck(:id)
    # rubocop:disable Rails/SkipsModelValidations
    BroadcastRecipient.where(id: ids).update_all(status: BroadcastRecipient.statuses[:pending], sent_at: nil, send_after: nil,
                                                 message_id: nil, error: nil, updated_at: Time.current)
    # rubocop:enable Rails/SkipsModelValidations
    ids.size
  end
end
