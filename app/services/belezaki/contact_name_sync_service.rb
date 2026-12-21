# Sincroniza o nome das clientes de uma conta com o salão no belezaki.
#
# Lê o feed de nomes do belezaki (`clients/names`) a partir do último cursor:
#   * o belezaki tem o nome salvo → o contato passa a se chamar assim (ele vence
#     o nome do perfil do WhatsApp);
#   * o belezaki não tem nome (`name: nil`) e o contato tem → o nome volta para o
#     belezaki, que só preenche ficha sem nome.
# As regras estão em Belezaki::ContactName.
#
# O cursor fica no Redis por conta. Só avança depois que a página inteira foi
# aplicada, então uma falha no meio repete a página na próxima rodada — e as
# duas operações são idempotentes. Perder o cursor só custa uma releitura completa.
class Belezaki::ContactNameSyncService
  MAX_PAGES = 20

  def initialize(account:)
    @account = account
  end

  def perform
    external_id = Belezaki::TenantResolver.external_id(@account)
    return if external_id.blank?

    client = Ai::Belezaki::AgentClient.new(external_id: external_id)
    cursor = Redis::Alfred.get(cursor_key)
    MAX_PAGES.times do
      page = client.client_names(cursor: cursor)
      offers = Array(page['names']).filter_map { |entry| apply(entry) }
      client.fill_client_names(offers) if offers.any?
      cursor = page['next_cursor'].presence || cursor
      Redis::Alfred.set(cursor_key, cursor) if cursor
      break unless page['has_more']
    end
  end

  private

  # Aplica uma entrada do feed aos contatos do número; devolve o nome a oferecer
  # ao belezaki, se houver (um por número).
  def apply(entry)
    contacts = @account.contacts.where(phone_number: Belezaki::ContactName.phone_variants(entry['phone']))
    offers = contacts.filter_map do |contact|
      action, name = Belezaki::ContactName.decide(contact_name: contact.name, belezaki_name: entry['name'])
      contact.update!(name: name) if action == :rename
      { phone: contact.phone_number, name: name } if action == :offer
    end
    offers.first
  end

  def cursor_key
    format(Redis::RedisKeys::BELEZAKI_NAMES_CURSOR, account_id: @account.id)
  end
end
