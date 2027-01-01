# frozen_string_literal: true
RSpec.describe Hyrax::CitationsBehaviors::NameBehavior do
  subject(:behavior) { Class.new { include Hyrax::CitationsBehaviors::NameBehavior }.new }

  describe '#surname_first' do
    it 'moves the given name after the surnames' do
      expect(behavior.surname_first('Gary Jordan')).to eq('Jordan, Gary')
    end

    it 'leaves a name that already has a comma alone' do
      expect(behavior.surname_first('Jordan, Gary')).to eq('Jordan, Gary')
    end

    it 'leaves a single-word name alone' do
      expect(behavior.surname_first('Cher')).to eq('Cher')
    end

    it 'leaves an organization name in full' do
      expect(behavior.surname_first('Test University')).to eq('Test University')
      expect(behavior.surname_first('University of Tennessee, Knoxville. Libraries'))
        .to eq('University of Tennessee, Knoxville. Libraries')
    end

    it 'drops life dates from a Library of Congress name heading' do
      expect(behavior.surname_first('Delaney, Beauford, 1901-1979')).to eq('Delaney, Beauford')
    end
  end

  describe '#abbreviate_name' do
    it 'abbreviates the given name' do
      expect(behavior.abbreviate_name('Gary Jordan')).to eq('Jordan, G.')
    end

    it 'leaves a single-word name alone' do
      expect(behavior.abbreviate_name('Cher')).to eq('Cher')
    end

    it 'leaves an organization name in full' do
      expect(behavior.abbreviate_name('Test University')).to eq('Test University')
      expect(behavior.abbreviate_name('University of Tennessee, Knoxville. Libraries'))
        .to eq('University of Tennessee, Knoxville. Libraries')
    end

    it 'abbreviates the given name, not the life dates, in a name heading' do
      expect(behavior.abbreviate_name('Delaney, Beauford, 1901-1979')).to eq('Delaney, B.')
      expect(behavior.abbreviate_name('Delaney, Beauford, 1901-')).to eq('Delaney, B.')
    end

    it 'abbreviates the given name when a suffix follows it' do
      expect(behavior.abbreviate_name('Smith, John, Jr.')).to eq('Smith, J.')
    end
  end

  describe '#given_name_first' do
    it 'moves the given name before the surname' do
      expect(behavior.given_name_first('Jordan, Gary')).to eq('Gary Jordan')
    end

    it 'leaves an organization name in full' do
      expect(behavior.given_name_first('University of Tennessee, Knoxville. Libraries'))
        .to eq('University of Tennessee, Knoxville. Libraries')
    end

    it 'drops life dates from a Library of Congress name heading' do
      expect(behavior.given_name_first('Delaney, Beauford, 1901-1979')).to eq('Beauford Delaney')
    end
  end
end
