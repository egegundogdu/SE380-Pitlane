-- Free text had no upper bound, so one save could store megabytes in a note.
-- These bounds sit far above what the app's fields let anyone type. NOT VALID
-- leaves rows written before this migration as they are; every new write is
-- checked.
alter table public.vehicles
  add constraint vehicles_color_length check (length(color)<=100) not valid,
  add constraint vehicles_engine_length check (length(engine)<=100) not valid,
  add constraint vehicles_engine_status_note_length check (length(engine_status_note)<=500) not valid;
alter table public.odometer_readings
  add constraint odometer_readings_note_length check (length(note)<=500) not valid;
alter table public.service_records
  add constraint service_records_workshop_length check (length(workshop)<=250) not valid,
  add constraint service_records_notes_length check (length(notes)<=2000) not valid;
alter table public.stations
  add constraint stations_brand_length check (length(brand)<=250) not valid,
  add constraint stations_address_length check (length(address)<=500) not valid,
  add constraint stations_district_length check (length(district)<=250) not valid,
  add constraint stations_city_length check (length(city)<=250) not valid,
  add constraint stations_tax_no_length check (length(tax_no)<=20) not valid;
alter table public.fuel_entries
  add constraint fuel_entries_product_name_length check (length(product_name)<=250) not valid,
  add constraint fuel_entries_notes_length check (length(notes)<=2000) not valid;
alter table public.expenses
  add constraint expenses_notes_length check (length(notes)<=2000) not valid;
alter table public.appraisal_reports
  add constraint appraisal_reports_company_length check (length(company)<=250) not valid,
  add constraint appraisal_reports_notes_length check (length(notes)<=2000) not valid;
