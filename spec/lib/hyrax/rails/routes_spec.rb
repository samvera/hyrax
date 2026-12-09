# frozen_string_literal: true

RSpec.describe ActionDispatch::Routing::Mapper do
  describe '#namespaced_resources' do
    def draw(&block)
      ActionDispatch::Routing::RouteSet.new.tap { |routes| routes.draw(&block) }
    end

    def paths(routes)
      routes.routes.map { |route| route.path.spec.to_s.delete_suffix('(.:format)') }
    end

    it 'accepts route options as keywords' do
      routes = draw { namespaced_resources 'hyrax/my_work', only: [:show] }

      expect(paths(routes)).to contain_exactly('/concern/my_work/:id')
    end

    it 'accepts route options as a positional hash' do
      routes = draw { namespaced_resources 'hyrax/my_work', { only: [:show] } }

      expect(paths(routes)).to contain_exactly('/concern/my_work/:id')
    end
  end
end
