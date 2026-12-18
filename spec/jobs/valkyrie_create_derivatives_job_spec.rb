# frozen_string_literal: true

require 'hyrax/specs/spy_listener'

RSpec.describe ValkyrieCreateDerivativesJob, perform_enqueued: true do
  # Create a work with two files, the first will be the work's thumbnail
  let(:work) { FactoryBot.valkyrie_create(:hyrax_work, :with_member_file_sets, :with_thumbnail) }
  let(:upload_0) { FactoryBot.create(:uploaded_file, file_set_uri: file_sets[0].id, file: File.open('spec/fixtures/image.png')) }
  let(:upload_1) { FactoryBot.create(:uploaded_file, file_set_uri: file_sets[1].id, file: File.open('spec/fixtures/world.png')) }
  let(:file_id_0) { file_sets[0].original_file_id }
  let(:file_id_1) { file_sets[1].original_file_id }

  let(:characterizer) { double(characterize: fits_response) }
  let(:fits_response) { IO.read('spec/fixtures/png_fits.xml') }

  let(:derivatives_service) { instance_double("Hyrax::FileSetDerivativeService") }

  def file_sets
    Hyrax.custom_queries.find_child_file_sets(resource: work).to_a
  end

  before do
    # stub out characterization to avoid system calls. It's important some
    # amount of characterization happens so listeners fire.
    allow(Hydra::FileCharacterization).to receive(:characterize).and_return(fits_response)

    # This job depends on routes existing for the work. SimpleWork doesn't here, so skip it.
    allow(ContentUpdateEventJob).to receive(:perform_later)

    # Ingesting publishes `file.characterized`, whose listener enqueues a real
    # ValkyrieCreateDerivativesJob. Under `perform_enqueued: true` that runs
    # inline and shells out to ImageMagick on the fixture - which is slow and
    # intermittently fails ("no decode delegate ...") on a temp-file race. The
    # examples drive the job directly with a stubbed derivative service, so the
    # listener-enqueued run is unwanted setup noise; suppress it.
    allow(ValkyrieCreateDerivativesJob).to receive(:perform_later)

    # Using ValkyrieIngestJob here is slow and runs the job this spec is supposed to test.
    # It should instead be handled by factories once real files can be attached
    # in the Hyrax::Work and Hyrax::FileSet factories.
    ValkyrieIngestJob.perform_now(upload_0)
    ValkyrieIngestJob.perform_now(upload_1)
  end

  describe '.perform_now' do
    context 'with files including the work thumbnail' do
      before do
        allow(Hyrax::DerivativeService).to receive(:for).and_return derivatives_service
        allow(Hyrax.index_adapter).to receive(:save).and_call_original
      end

      it 'creates derivatives and reindexes the work once' do
        expect(derivatives_service).to receive(:create_derivatives).twice
        expect(Hyrax.index_adapter).to receive(:save).with(resource: work).once
        described_class.perform_now(file_sets[1].id, file_id_1)
        described_class.perform_now(file_sets[0].id, file_id_0)
      end
    end

    context 'with the stored original file' do
      let(:found_files) { [] }

      before do
        allow(Hyrax::DerivativeService).to receive(:for).and_return derivatives_service
        allow(Hyrax.storage_adapter).to receive(:find_by).and_wrap_original do |original, **kwargs|
          original.call(**kwargs).tap { |file| found_files << file }
        end
      end

      it 'closes the file after creating derivatives' do
        allow(derivatives_service).to receive(:create_derivatives)
        described_class.perform_now(file_sets[0].id, file_id_0)

        expect(found_files).not_to be_empty
        expect(found_files.map(&:io)).to all(be_closed)
      end

      it 'closes the file when creating derivatives raises' do
        allow(derivatives_service).to receive(:create_derivatives).and_raise(RuntimeError, 'derivatives failed')

        expect { described_class.perform_now(file_sets[0].id, file_id_0) }
          .to raise_error(RuntimeError, 'derivatives failed')
        expect(found_files).not_to be_empty
        expect(found_files.map(&:io)).to all(be_closed)
      end
    end

    context 'with a stream file that copies the original to a temp file' do
      let(:stream_file) do
        Valkyrie::StorageAdapter::StreamFile.new(id: Valkyrie::ID.new('shrine://example/original'),
                                                 io: StringIO.new('original bytes'))
      end
      let(:copies) { [] }

      before do
        allow(Hyrax::DerivativeService).to receive(:for).and_return derivatives_service
        allow(Hyrax.storage_adapter).to receive(:find_by).and_return(stream_file)
        allow(derivatives_service).to receive(:create_derivatives) do |path|
          copies << { path: path.to_s, existed: File.exist?(path) }
        end
      end

      it 'deletes the temp copy once derivatives are created' do
        described_class.perform_now(file_sets[0].id, file_id_0)

        expect(copies.size).to eq 1
        expect(copies.first[:existed]).to be true
        expect(File).not_to exist(copies.first[:path])
      end
    end
  end
end
