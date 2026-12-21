# Keeps the account's contacts named the way the salon saved them in belezaki,
# and fills belezaki clients saved without a name (Belezaki::ContactNameSyncService).
class Belezaki::ContactNameSyncJob < ApplicationJob
  queue_as :low

  def perform(account_id)
    Belezaki::ContactNameSyncService.new(account: Account.find(account_id)).perform
  end
end
