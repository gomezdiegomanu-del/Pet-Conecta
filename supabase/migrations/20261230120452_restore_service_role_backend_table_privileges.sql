grant all privileges on all tables in schema public to service_role;
grant usage, select, update on all sequences in schema public to service_role;
alter default privileges for role postgres in schema public
  grant all privileges on tables to service_role;
alter default privileges for role postgres in schema public
  grant usage, select, update on sequences to service_role;
