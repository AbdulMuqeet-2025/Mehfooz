-- Fictional demo-only Mehfooz seed data. Never represents a connected service.
insert into providers(id,name,slug,contact_phone,service_area,center_latitude,center_longitude,service_radius_km,provider_type,demo_mode) values
('10000000-0000-4000-8000-000000000001','Community Ambulance Service','community-demo','021-555-0101','Clifton, Saddar, PECHS',24.86,67.02,12,'Community',true),
('10000000-0000-4000-8000-000000000002','Welfare Ambulance Network','welfare-demo','021-555-0102','PECHS, Gulshan-e-Iqbal',24.87,67.05,15,'Welfare',true),
('10000000-0000-4000-8000-000000000003','Private Emergency Ambulance','private-demo','021-555-0103','Central Karachi',24.85,67.04,13,'Private',true),
('10000000-0000-4000-8000-000000000004','Hospital Ambulance','hospital-demo','021-555-0104','Gulshan-e-Iqbal, North Nazimabad',24.90,67.03,13,'Hospital',true),
('10000000-0000-4000-8000-000000000005','Rescue Service','rescue-demo','021-555-0105','Karachi demo service area',24.86,67.04,40,'Rescue',true)
on conflict do nothing;

insert into ambulances(id,provider_id,vehicle_number,vehicle_type,capabilities,latitude,longitude,current_status,eta_minutes,last_location_update,is_demo,legacy_id) values
('20000000-0000-4000-8000-000000000001',(select id from providers where slug='community-demo'),'CAS-104','General ambulance',array['BLS','Oxygen support'],24.8615,67.0099,'AVAILABLE',7,now(),true,'amb-1'),
('20000000-0000-4000-8000-000000000002',(select id from providers where slug='welfare-demo'),'WAN-208','Advanced ambulance',array['ALS','Oxygen support'],24.8731,67.0325,'DISPATCHED',11,now(),true,'amb-2'),
('20000000-0000-4000-8000-000000000003',(select id from providers where slug='private-demo'),'PEA-031','General ambulance',array['BLS'],24.8492,67.0411,'OFFERED',14,now(),true,'amb-3'),
('20000000-0000-4000-8000-000000000004',(select id from providers where slug='hospital-demo'),'HOS-412','Advanced ambulance',array['ALS','BLS','Oxygen support'],24.885,67.012,'EN_ROUTE',8,now(),true,'amb-4'),
('20000000-0000-4000-8000-000000000005',(select id from providers where slug='rescue-demo'),'RS-115','General ambulance',array['BLS'],24.8352,67.021,'OUT_OF_SERVICE',null,now(),true,'amb-5'),
('20000000-0000-4000-8000-000000000006',(select id from providers where slug='community-demo'),'CAS-107','Wheelchair ambulance',array['Wheelchair accessible','BLS'],24.897,67.055,'OFFERED',18,now(),true,'amb-6'),
('20000000-0000-4000-8000-000000000007',(select id from providers where slug='welfare-demo'),'WAN-219','Advanced ambulance',array['ALS'],24.822,67.002,'AVAILABLE',20,now(),true,'amb-7'),
('20000000-0000-4000-8000-000000000008',(select id from providers where slug='private-demo'),'PEA-045','General ambulance',array['Oxygen support','BLS'],24.86,67.08,'RETURNING',null,now(),true,'amb-8'),
('20000000-0000-4000-8000-000000000009',(select id from providers where slug='hospital-demo'),'HOS-427','Advanced ambulance',array['ALS','Oxygen support'],24.91,67.035,'AVAILABLE',25,now(),true,'amb-9'),
('20000000-0000-4000-8000-000000000010',(select id from providers where slug='rescue-demo'),'RS-123','General ambulance',array['BLS','Oxygen support'],24.843,67.068,'AVAILABLE',16,now(),true,'amb-10'),
('20000000-0000-4000-8000-000000000011',(select id from providers where slug='community-demo'),'CAS-118','Advanced ambulance',array['ALS','Oxygen support'],24.8541,67.0307,'AVAILABLE',9,now(),true,'amb-11'),
('20000000-0000-4000-8000-000000000012',(select id from providers where slug='welfare-demo'),'WAN-226','General ambulance',array['BLS','Oxygen support'],24.9372,67.0551,'AVAILABLE',15,now(),true,'amb-12'),
('20000000-0000-4000-8000-000000000013',(select id from providers where slug='private-demo'),'PEA-052','Advanced ambulance',array['ALS','BLS'],24.8174,67.0624,'AVAILABLE',12,now(),true,'amb-13'),
('20000000-0000-4000-8000-000000000014',(select id from providers where slug='hospital-demo'),'HOS-439','General ambulance',array['BLS','Oxygen support'],24.9604,67.0718,'AVAILABLE',22,now(),true,'amb-14'),
('20000000-0000-4000-8000-000000000015',(select id from providers where slug='rescue-demo'),'RS-137','Advanced ambulance',array['ALS','Oxygen support'],24.8921,67.0417,'AVAILABLE',13,now(),true,'amb-15')
on conflict do nothing;

update ambulances set location_label = case vehicle_number when 'CAS-104' then 'Saddar' when 'WAN-208' then 'PECHS' when 'PEA-031' then 'Clifton' when 'HOS-412' then 'Saddar' when 'RS-115' then 'DHA' when 'CAS-107' then 'Gulshan-e-Iqbal' when 'WAN-219' then 'Clifton' when 'PEA-045' then 'Federal B Area' when 'HOS-427' then 'North Nazimabad' when 'RS-123' then 'PECHS' when 'CAS-118' then 'Saddar' when 'WAN-226' then 'Nazimabad' when 'PEA-052' then 'DHA' when 'HOS-439' then 'Malir' when 'RS-137' then 'Korangi' else location_label end where vehicle_number in ('CAS-104','WAN-208','PEA-031','HOS-412','RS-115','CAS-107','WAN-219','PEA-045','HOS-427','RS-123','CAS-118','WAN-226','PEA-052','HOS-439','RS-137') and location_label is null;

insert into emergency_requests(id,requester_name,requester_phone,emergency_type,description,patient_count,pickup_address,pickup_latitude,pickup_longitude,required_capabilities,request_status,assigned_ambulance_id,assigned_provider_id,estimated_arrival,demo_mode,request_code) values
('30000000-0000-4000-8000-000000000001','Demo Patient A','03000000001','Medical Emergency','Fictional dispatcher walkthrough record',1,'Clifton, Karachi (demo)',24.8138,67.0308,array['BLS'],'SEARCHING',null,null,null,true,'MZ-DEMO-101'),
('30000000-0000-4000-8000-000000000002','Demo Patient B','03000000002','Road Accident','Fictional sample request',1,'PECHS, Karachi (demo)',24.867,67.066,array['ALS'],'CONFIRMED',(select id from ambulances where legacy_id='amb-2'),(select id from providers where slug='welfare-demo'),now()+interval '11 minutes',true,'MZ-DEMO-102'),
('30000000-0000-4000-8000-000000000003','Demo Patient C','03000000003','Breathing Difficulty','Fictional sample request',1,'Gulshan-e-Iqbal, Karachi (demo)',24.92,67.09,array['Oxygen support'],'EN_ROUTE',(select id from ambulances where legacy_id='amb-4'),(select id from providers where slug='hospital-demo'),now()+interval '8 minutes',true,'MZ-DEMO-103'),
('30000000-0000-4000-8000-000000000004','Demo Patient D','03000000004','Injury','Fictional completed sample request',1,'Saddar, Karachi (demo)',24.86,67.01,array[]::text[],'COMPLETED',(select id from ambulances where legacy_id='amb-3'),(select id from providers where slug='private-demo'),now()-interval '1 hour',true,'MZ-DEMO-104'),
('30000000-0000-4000-8000-000000000005','Demo Patient E','03000000005','Pregnancy / Maternity','Fictional escalated sample request',1,'North Nazimabad, Karachi (demo)',24.94,67.03,array['BLS'],'ESCALATED',null,null,null,true,'MZ-DEMO-105')
on conflict do nothing;

insert into dispatch_offers(id,emergency_request_id,provider_id,ambulance_id,offer_position,offer_status,accepted_at,response_deadline) values
('40000000-0000-4000-8000-000000000002',(select id from emergency_requests where request_code='MZ-DEMO-102'),(select id from providers where slug='welfare-demo'),(select id from ambulances where legacy_id='amb-2'),1,'ACCEPTED',now()-interval '18 minutes',null),
('40000000-0000-4000-8000-000000000003',(select id from emergency_requests where request_code='MZ-DEMO-103'),(select id from providers where slug='hospital-demo'),(select id from ambulances where legacy_id='amb-4'),1,'ACCEPTED',now()-interval '12 minutes',null),
('40000000-0000-4000-8000-000000000004',(select id from emergency_requests where request_code='MZ-DEMO-104'),(select id from providers where slug='private-demo'),(select id from ambulances where legacy_id='amb-3'),1,'COMPLETED',now()-interval '90 minutes',null),
('40000000-0000-4000-8000-000000000011',(select id from emergency_requests where request_code='MZ-DEMO-101'),(select id from providers where slug='private-demo'),(select id from ambulances where legacy_id='amb-3'),1,'PENDING',null,now()+interval '45 seconds'),
('40000000-0000-4000-8000-000000000012',(select id from emergency_requests where request_code='MZ-DEMO-101'),(select id from providers where slug='rescue-demo'),(select id from ambulances where legacy_id='amb-10'),2,'QUEUED',null,null),
('40000000-0000-4000-8000-000000000013',(select id from emergency_requests where request_code='MZ-DEMO-101'),(select id from providers where slug='community-demo'),(select id from ambulances where legacy_id='amb-1'),3,'QUEUED',null,null),
('40000000-0000-4000-8000-000000000051',(select id from emergency_requests where request_code='MZ-DEMO-105'),(select id from providers where slug='community-demo'),(select id from ambulances where legacy_id='amb-6'),1,'PENDING',null,now()+interval '45 seconds'),
('40000000-0000-4000-8000-000000000052',(select id from emergency_requests where request_code='MZ-DEMO-105'),(select id from providers where slug='rescue-demo'),(select id from ambulances where legacy_id='amb-10'),2,'QUEUED',null,null)
on conflict do nothing;

insert into dispatch_events(id,emergency_request_id,event_type,event_message,actor_type,event_key) values
('50000000-0000-4000-8000-000000000001',(select id from emergency_requests where request_code='MZ-DEMO-101'),'SEARCHING','Searching connected demo fleet','SYSTEM','seed|MZ-DEMO-101|SEARCHING'),
('50000000-0000-4000-8000-000000000002',(select id from emergency_requests where request_code='MZ-DEMO-102'),'CONFIRMED','Demo ambulance confirmed','PROVIDER','seed|MZ-DEMO-102|CONFIRMED'),
('50000000-0000-4000-8000-000000000003',(select id from emergency_requests where request_code='MZ-DEMO-103'),'EN_ROUTE','Demo ambulance en route','PROVIDER','seed|MZ-DEMO-103|EN_ROUTE'),
('50000000-0000-4000-8000-000000000004',(select id from emergency_requests where request_code='MZ-DEMO-104'),'COMPLETED','Demo request completed','PROVIDER','seed|MZ-DEMO-104|COMPLETED'),
('50000000-0000-4000-8000-000000000005',(select id from emergency_requests where request_code='MZ-DEMO-105'),'ESCALATED','Demo request escalated to next provider','SYSTEM','seed|MZ-DEMO-105|ESCALATED')
on conflict do nothing;