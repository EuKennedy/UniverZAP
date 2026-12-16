require 'rails_helper'

RSpec.describe Broadcasts::ContactTokenResolver do
  let(:contact) { create(:contact, name: 'RENATA Rubia Aln Liso 9', phone_number: '+5531900000001') }
  let(:template) { { 'processed_params' => { 'body' => { '1' => '{contact.whatsapp_name}', '2' => '{contact.name}' } } } }

  def resolved
    described_class.new(contact).resolve(template).dig('processed_params', 'body')
  end

  it 'usa o nome que a pessoa pôs no próprio WhatsApp' do
    contact.update!(additional_attributes: { 'whatsapp_name' => '🌸 Rê Souza 🌸' })

    expect(resolved).to eq('1' => 'Rê Souza', '2' => 'RENATA Rubia Aln Liso 9')
  end

  it 'sem perfil conhecido usa só o primeiro nome salvo' do
    expect(resolved['1']).to eq('Renata')
  end

  it 'sem perfil conhecido usa a palavra depois do ponto, quando há' do
    template['processed_params']['body']['1'] = '{contact.whatsapp_name.Profissional}'
    contact.update!(additional_attributes: { 'whatsapp_name' => '🌸' })

    expect(resolved['1']).to eq('Profissional')
  end
end
