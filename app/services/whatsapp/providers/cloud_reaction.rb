# Reação pela Cloud API, em nome do número da caixa.
# Docs: https://developers.facebook.com/docs/whatsapp/cloud-api/messages/reaction-messages
#
# Módulo à parte para WhatsappCloudService caber no ClassLength; usa o
# `phone_id_path`, os headers e a leitura de erro de lá.
module Whatsapp::Providers::CloudReaction
  class Refused < StandardError; end

  # `message_id` é o wamid da mensagem reagida; emoji vazio tira a reação.
  def send_reaction(phone_number, message_id, emoji)
    response = HTTParty.post(
      "#{phone_id_path}/messages",
      headers: api_headers,
      body: { messaging_product: 'whatsapp', recipient_type: 'individual', to: phone_number, type: 'reaction',
              reaction: { message_id: message_id, emoji: emoji } }.to_json
    )
    return if response.success? && response.parsed_response['error'].blank?

    raise Refused, "#{response.code} #{error_message(response)}"
  end
end
