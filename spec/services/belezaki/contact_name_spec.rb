require 'rails_helper'

RSpec.describe Belezaki::ContactName do
  describe '.placeholder?' do
    it 'treats blank, phone-only and symbol-only names as no name' do
      ['', '   ', nil, '5511900000001', '+55 (11) 90000-0001', '-', '?'].each do |name|
        expect(described_class.placeholder?(name)).to be(true), name.inspect
      end
    end

    it 'accepts real names, with accents, emoji or digits' do
      ['Joana', 'Érica', 'Bia 2', 'Lú 💜'].each { |name| expect(described_class.placeholder?(name)).to be(false), name }
    end
  end

  describe '.decide' do
    it 'renames the contact to the name saved in belezaki, over the WhatsApp profile name' do
      expect(described_class.decide(contact_name: 'Mah 💅', belezaki_name: '  Maria   Souza ')).to eq([:rename, 'Maria Souza'])
    end

    it 'keeps a contact that already has the belezaki name' do
      expect(described_class.decide(contact_name: 'Maria Souza', belezaki_name: 'Maria Souza')).to eq([:keep, nil])
    end

    it 'offers the contact name when belezaki has none' do
      expect(described_class.decide(contact_name: 'Joana Prado', belezaki_name: nil)).to eq([:offer, 'Joana Prado'])
      expect(described_class.decide(contact_name: 'Joana Prado', belezaki_name: '+5511900000002')).to eq([:offer, 'Joana Prado'])
    end

    it 'does nothing when neither side has a real name' do
      expect(described_class.decide(contact_name: '+5511900000002', belezaki_name: nil)).to eq([:keep, nil])
    end
  end

  describe '.phone_variants' do
    it 'matches a mobile stored with or without the 9th digit' do
      expect(described_class.phone_variants('5511900000001')).to eq(['+5511900000001', '+551100000001'])
      expect(described_class.phone_variants('551180000001')).to eq(['+551180000001', '+5511980000001'])
    end

    it 'leaves landlines and foreign numbers alone' do
      expect(described_class.phone_variants('551130000001')).to eq(['+551130000001'])
      expect(described_class.phone_variants('14155550100')).to eq(['+14155550100'])
    end
  end
end
