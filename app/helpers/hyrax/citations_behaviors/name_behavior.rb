# frozen_string_literal: true
module Hyrax
  module CitationsBehaviors
    module NameBehavior
      include Hyrax::CitationsBehaviors::CommonBehavior

      # Words that mark a creator as an organization rather than a person,
      # e.g. "Test University" or "University of Tennessee, Knoxville. Libraries".
      # Organization names are cited in full, never inverted or abbreviated.
      ORGANIZATION_NAME_PATTERN = /\b(university|universities|college|school|institute|institution|museum|library|libraries|archive|archives|department|ministry|bureau|commission|committee|society|association|foundation|corporation|company|hospital|observatory|laboratory|laboratories|center|centre|publishers?|national|government|council|agency|administration|consortium|federation|gallery|orchestra|inc\.?|ltd\.?|llc|gmbh)\b/i

      # Trailing life dates in a Library of Congress name heading,
      # e.g. the ", 1901-1979" in "Delaney, Beauford, 1901-1979".
      LIFE_DATES_PATTERN = /,\s*(?:ca\.\s*)?\d{3,4}\s*[-–]\s*\d{0,4}\s*\.?\s*\z/i

      # return all unique authors with end punctuation removed
      def author_list(work)
        all_authors(work) { |author| clean_end_punctuation(CGI.escapeHTML(author)) }
      end

      # return all unique authors of a work or nil if none
      def all_authors(work, &block)
        authors = work.creator.uniq.compact
        block_given? ? authors.map(&block) : authors
      end

      def given_name_first(name)
        name = strip_life_dates(clean_end_punctuation(name))
        return name if organization_name?(name)
        return name unless name.include?(',')
        temp_name = name.split(/,\s*/)
        return name if temp_name[1].nil?
        temp_name[1] + " " + temp_name.first
      end

      def surname_first(name)
        name = name.join('') if name.is_a? Array
        name = strip_life_dates(name)
        return name if organization_name?(name)
        # make sure we handle "Cher" correctly
        return name if name.include?(',')
        name_segments = name.split(' ')
        given_name = name_segments.first
        surnames = name_segments[1..-1]
        if surnames.present?
          "#{surnames.join(' ')}, #{given_name}"
        else
          given_name
        end
      end

      def abbreviate_name(name)
        abbreviated_name = ''
        name = name.join('') if name.is_a? Array
        name = strip_life_dates(name)
        return name if organization_name?(name)

        # make sure we handle "Cher" correctly
        return name unless name.include?(' ') || name.include?(',')
        name = surname_first(name)
        name_segments = name.split(/,\s*/)
        abbreviated_name += name_segments.first
        # The given name is the second segment. Later segments are not part
        # of the name (life dates are stripped above, suffixes such as "Jr."
        # may follow), so they must not supply the initial.
        abbreviated_name += ", #{name_segments[1].first}" if name_segments[1]
        abbreviated_name + "."
      end

      def organization_name?(name)
        ORGANIZATION_NAME_PATTERN.match?(name.to_s)
      end

      def strip_life_dates(name)
        name.to_s.sub(LIFE_DATES_PATTERN, '')
      end
    end
  end
end
