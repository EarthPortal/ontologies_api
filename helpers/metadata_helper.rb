require 'sinatra/base'
require 'date'

module Sinatra
  module Helpers
    module MetadataHelper

      def klass_metadata(klass, type)
        all_attr = []
        klass.attributes(:all).each do |attr|

          if LinkedData.settings.id_url_prefix.nil? || LinkedData.settings.id_url_prefix.empty?
            id_url_prefix = "http://data.bioontology.org/"
          else
            id_url_prefix = LinkedData.settings.id_url_prefix
          end

          attr_settings = {}
          attr_settings[:@id] = "#{id_url_prefix}#{type}/#{attr.to_s}"
          attr_settings[:@type] = "#{id_url_prefix}metadata/#{type.camelize}"
          attr_settings[:attribute] = attr.to_s

          # Get metadata namespace
          if klass.attribute_settings(attr)[:namespace].nil?
            attr_settings[:namespace] = nil
          else
            attr_settings[:namespace] = klass.attribute_settings(attr)[:namespace].to_s
          end

          # Get metadata label if one
          if klass.attribute_settings(attr)[:label].nil?
            attr_settings[:label] = nil
          else
            attr_settings[:label] = klass.attribute_settings(attr)[:label]
          end

          # Get if it is an extracted metadata
          extracted = klass.attribute_settings(attr)[:extractedMetadata]
          if extracted
            attr_settings[:extracted] = extracted == "once" ? "once" : true
          else
            attr_settings[:extracted] = false
          end

          # Get mappings of the metadata
          if klass.attribute_settings(attr)[:metadataMappings].nil?
            attr_settings[:metadataMappings] = nil
          else
            attr_settings[:metadataMappings] = klass.attribute_settings(attr)[:metadataMappings]
          end

          # Get enforced from the metadata
          if klass.attribute_settings(attr)[:enforce].nil?
            attr_settings[:enforce] = []
          else
            attr_settings[:enforce] = []
            klass.attribute_settings(attr)[:enforce].each do |enforced|
              next if enforced.is_a? Proc
              attr_settings[:enforce] << enforced.to_s
            end
          end

          # Get enforcedValues: from the ontology given in enforcedValuesFrom (e.g. MOD) when it is loaded,
          # else from the scheme file
          attr_settings[:enforcedValues] = enforced_values_from_ontology(klass.attribute_settings(attr)[:enforcedValuesFrom]) ||
                                           klass.attribute_settings(attr)[:enforcedValues]

          # Get display from the metadata
          if klass.attribute_settings(attr)[:display].nil?
            attr_settings[:category] = "no"
          else
            attr_settings[:category] = klass.attribute_settings(attr)[:display]
          end

          unless klass.attribute_settings(attr)[:helpText].nil?
            attr_settings[:helpText] = klass.attribute_settings(attr)[:helpText]
          end

          unless klass.attribute_settings(attr)[:description].nil?
            attr_settings[:description] = klass.attribute_settings(attr)[:description]
          end

          unless klass.attribute_settings(attr)[:example].nil?
            attr_settings[:example] = klass.attribute_settings(attr)[:example]
          end

          attr_settings[:@context] =  {
            "@vocab" => "#{id_url_prefix}metadata/"
          }

          all_attr << attr_settings
        end
        all_attr
      end

      # Values proposed for an attribute, read from an ontology loaded in the portal: the instances of a class,
      # as { instance URI => label } sorted by label. source = enforcedValuesFrom of the scheme file,
      # e.g. { ontology: "MOD", class: "http://purl.org/dc/terms/LicenseDocument" }.
      # nil (the list of the scheme file is then used) when there is no source, no ready submission or no instance.
      def enforced_values_from_ontology(source)
        return nil if source.nil?

        submission = LinkedData::Models::Ontology.find(source[:ontology].to_s).first&.latest_submission
        return nil if submission.nil?

        instances = in_portal_language do
          LinkedData::InstanceLoader.instances_by_class_where_query(submission, class_id: source[:class]).all
        end
        return nil if instances.empty?

        values = instances.to_h { |instance| [instance.id.to_s, Array(instance.label).first] }
        values.sort_by { |id, label| (label || id).to_s.downcase }.to_h
      rescue StandardError
        nil
      end

      # Runs the block with the portal language (English) as requested language, whatever the language asked
      # by the request, then gives back the requested language
      def in_portal_language
        requested_lang = RequestStore.store[:requested_lang]
        RequestStore.store[:requested_lang] = Goo.portal_language
        yield
      ensure
        RequestStore.store[:requested_lang] = requested_lang
      end
    end
  end
end

helpers Sinatra::Helpers::MetadataHelper

