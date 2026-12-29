-- Limit all Community attachments (JPG, PNG and one-page PDFs) to 2 MB.
update storage.buckets
set file_size_limit = 2097152
where id = 'community-media';
