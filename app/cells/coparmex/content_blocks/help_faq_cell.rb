# frozen_string_literal: true

module Coparmex
  module ContentBlocks
    class HelpFaqCell < Decidim::ViewModel
      private

      def help_path
        decidim.pages_path
      end
    end
  end
end
