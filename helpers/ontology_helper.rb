require 'sinatra/base'
require 'json'
require 'fileutils'

module Sinatra
  module Helpers
    module OntologyHelper

      #ISO_LANGUAGE_LIST = ::JSON.parse(IO.read("public/language_iso-639-1.json"))

      ##
      # Create a new OntologySubmission object based on the request data
      def create_submission(ont)
        params = @params

        # Only the administrators of the ontology and the portal administrators can add a version to it.
        # Checked first, before anything is created or copied: the models do not check the save of a new object.
        ont.bring(:administeredBy) if ont.bring?(:administeredBy)
        check_write_access(ont)

        submission_id = ont.next_submission_id

        # Create OntologySubmission
        ont_submission = instance_from_params(OntologySubmission, params)
        ont_submission.ontology = ont
        ont_submission.submissionId = submission_id

        # Get file info
        filename, tmpfile = add_file_to_submission(ont, ont_submission)
        # The file copied just now for this new version (nil when no file was sent): removed if the version is refused
        copied_file = tmpfile ? ont_submission.uploadFilePath : nil
        # if no actual file was uploaded, we remove the file parameters
        if filename.nil? && tmpfile.nil?
          params.delete("uploadFilePath")
          params.delete("diffFilePath")
        end
        
        # Add new format if it doesn't exist
        if ont_submission.hasOntologyLanguage.nil?
          if params["hasOntologyLanguage"].nil? || params["hasOntologyLanguage"].empty?
            remove_copied_file(copied_file)
            error 422, "You must specify the ontology format using the `hasOntologyLanguage` parameter"
          end
          ont_submission.hasOntologyLanguage = OntologyFormat.find(params["hasOntologyLanguage"]).first
        end

        # Check if the naturalLanguage provided is a valid ISO-639-1 code (not used anymore, we let lexvo URI)
=begin
        if !ont_submission.naturalLanguage.nil?
          if ISO_LANGUAGE_LIST.has_key?(ont_submission.naturalLanguage.downcase)
            ont_submission.naturalLanguage = ont_submission.naturalLanguage.downcase
          else
            error 422, "You must specify a valid 2 digits language code (ISO-639-1) for naturalLanguage"
          end
        end
=end

        if ont_submission.valid?
          ont_submission.save
          cron = NcboCron::Models::OntologySubmissionParser.new
          cron.queue_submission(ont_submission, {all: true, params: params})
        else
          remove_copied_file(copied_file)
          error 400, ont_submission.errors
        end

        ont_submission
      end

      ##
      # Remove the file copied by add_file_to_submission for a new version that is refused, and its folder when it
      # becomes empty: a refused request leaves nothing on the server
      def remove_copied_file(file_path)
        return if file_path.nil?

        FileUtils.rm_f(file_path)
        folder = File.dirname(file_path)
        Dir.rmdir(folder) if Dir.exist?(folder) && Dir.empty?(folder)
      end


      ##
      # Add a file to the submission if a file exists in the params
      def add_file_to_submission(ont, submission)
        filename, tmpfile = file_from_request
        if tmpfile
          # Only the administrators of the ontology and the portal administrators can send a file for it.
          # Checked before the copy: the copy replaces the stored file even when the save is refused later.
          ont.bring(:administeredBy) if ont.bring?(:administeredBy)
          check_write_access(ont)
          if filename.nil?
            error 400, "Failure to resolve ontology filename from upload file."
          end
          # Copy tmpfile to appropriate location
          ont.bring(:acronym) if ont.bring?(:acronym)
          # Ensure the ontology acronym is available
          if ont.acronym.nil?
            error 500, "Failure to resolve ontology acronym"
          end
          file_location = OntologySubmission.copy_file_repository(ont.acronym, submission.submissionId, tmpfile, filename)
          submission.uploadFilePath = file_location
        end
        return filename, tmpfile
      end

      # reject private ontologies in groups and categories 
      def reject_private_ontologies(items)
        items.each do |item|
          public_ontologies = item.ontologies.reject { |ontology| ontology.viewingRestriction == "private" }
          item.instance_variable_set(:@ontologies, public_ontologies)
        end
      end

    end
  end
end

helpers Sinatra::Helpers::OntologyHelper
