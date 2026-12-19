# frozen_string_literal: true
RSpec.describe Hyrax::WorkSearchBuilder do
  let(:me) { FactoryBot.create(:user) }
  let(:scope) { FakeSearchBuilderScope.new(current_user: me) }
  let(:builder) { described_class.new(scope).with(params) }
  let(:params) { { id: '123abc' } }

  before do
    allow(builder).to receive(:gated_discovery_filters).and_return(["access_filter1", "access_filter2"])

    # This prevents any generated classes from interfering with this test:
    allow(builder).to receive(:work_classes).and_return([Monograph])
  end

  let(:class_filter_string) do
    ([Monograph.to_s] + Hyrax::ModelRegistry.collection_rdf_representations).uniq.join(',')
  end

  describe "#query" do
    subject { builder.query }

    let(:depositor) { 'someone.else@example.com' }
    let(:doc) { SolrDocument.new(id: '123abc', Hyrax::DepositSearchBuilder.depositor_field => [depositor]) }

    before do
      allow(SolrDocument).to receive(:find).and_return(doc)
    end

    context "when the current_work has a workflow entity" do
      before do
        expect(Hyrax::Workflow::PermissionQuery).to receive(:scope_permitted_workflow_actions_available_for_current_state)
          .with(user: me,
                entity: doc).and_return(roles)
      end
      context "and the current user has a role" do
        let(:roles) { [double] }

        it "filters for id, access, suppressed and type" do
          expect(subject[:fq]).to eq ["access_filter1 OR access_filter2",
                                      "{!terms f=has_model_ssim}#{class_filter_string}",
                                      "{!raw f=id}123abc"]
        end
      end
      context "and the current user doesn't have a role" do
        let(:roles) { [] }

        context "and the current user is not the depositor" do
          it "filters for id, access, suppressed and type" do
            expect(subject[:fq]).to eq ["access_filter1 OR access_filter2",
                                        "{!terms f=has_model_ssim}#{class_filter_string}",
                                        "-suppressed_bsi:true",
                                        "{!raw f=id}123abc"]
          end
        end

        context "and the current user is the depositor" do
          let(:depositor) { me.user_key }

          it "filters for id, access, suppressed and type" do
            expect(subject[:fq]).to eq ["access_filter1 OR access_filter2",
                                        "{!terms f=has_model_ssim}#{class_filter_string}",
                                        "{!raw f=id}123abc"]
          end
        end
      end
    end

    context "when the current_work doesn't have a workflow entity" do
      before do
        expect(Hyrax::Workflow::PermissionQuery).to receive(:scope_permitted_workflow_actions_available_for_current_state)
          .and_raise(Sipity::ConversionError.new(double))
      end

      context "and the current user is not the depositor" do
        it "filters for id, access, suppressed and type" do
          expect(subject[:fq]).to eq ["access_filter1 OR access_filter2",
                                      "{!terms f=has_model_ssim}#{class_filter_string}",
                                      "-suppressed_bsi:true",
                                      "{!raw f=id}123abc"]
        end
      end

      context "and the current user is the depositor" do
        let(:depositor) { me.user_key }

        it "filters for id, access, suppressed and type" do
          expect(subject[:fq]).to eq ["access_filter1 OR access_filter2",
                                      "{!terms f=has_model_ssim}#{class_filter_string}",
                                      "{!raw f=id}123abc"]
        end
      end
    end
  end

  describe "#gated_discovery_filters" do
    subject { builder.gated_discovery_filters }

    let(:doc) { SolrDocument.new(id: '123abc') }

    before do
      allow(builder).to receive(:gated_discovery_filters).and_call_original
      allow(SolrDocument).to receive(:find).with('123abc').and_return(doc)
      allow(Hyrax::SuppressedWorkAccess).to receive(:reviewer?).with(document: doc, user: me).and_return(reviewer)
    end

    context "when the current user reviews the suppressed work" do
      let(:reviewer) { true }

      it { is_expected.to be_empty }
    end

    context "when the current user does not review the work" do
      let(:reviewer) { false }

      it "keeps the user's read access filter" do
        expect(subject.flatten).to include("read_access_person_ssim:#{me.user_key}")
      end
    end
  end
end
