# Uma vez por semana a sincronização de nomes relê o feed do belezaki do começo.
#
# O feed é incremental: só traz a ficha que mudou. Duas coisas escapam disso e a
# releitura cobre as duas:
#   * ficha sem nome no belezaki que passou pelo feed antes de o contato ter
#     nome aqui (o WhatsApp mandou o nome depois) — agora o nome vai;
#   * o número que trocou de ficha dona só porque outra ganhou agendamentos.
# Apaga o cursor de cada conta conectada; o Belezaki::ContactNameSyncAllJob
# seguinte começa do início, 20 páginas por rodada, e as duas operações são
# idempotentes.
class Belezaki::ContactNameFullResyncJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    Integrations::Hook.enabled.where(app_id: Belezaki::TenantResolver::APP_ID).find_each do |hook|
      Redis::Alfred.delete(format(Redis::RedisKeys::BELEZAKI_NAMES_CURSOR, account_id: hook.account_id))
    end
  end
end
