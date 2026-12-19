-- Demo seed data: a fictional helpdesk, 30 Nov - 19 Dec 2026.
-- All people, tickets, and emails are invented for demonstration
-- (example.com addresses); nothing here is real customer data.
-- Reporting queries take an :as_of timestamp; the demo default is
-- 2026-12-19 12:00:00, so the open queue below is "as of" that moment:
-- 5 breached tickets, 2 due within 8 hours, 2 unassigned.

INSERT INTO users (id, name, email, role, department, created_at) VALUES
    (1,  'Maya Chen',     'maya.chen@example.com',     'agent',     'IT Support',  '2026-01-05 09:00:00'),
    (2,  'Liam Doyle',    'liam.doyle@example.com',    'agent',     'IT Support',  '2026-01-05 09:00:00'),
    (3,  'Priya Sharma',  'priya.sharma@example.com',  'agent',     'IT Support',  '2026-02-02 09:00:00'),
    (4,  'Noah Tremblay', 'noah.tremblay@example.com', 'agent',     'IT Support',  '2026-03-02 09:00:00'),
    (5,  'Sara Ahmed',    'sara.ahmed@example.com',    'requester', 'Finance',     '2026-01-12 09:00:00'),
    (6,  'Tom Becker',    'tom.becker@example.com',    'requester', 'Operations',  '2026-01-12 09:00:00'),
    (7,  'Julia Kim',     'julia.kim@example.com',     'requester', 'Sales',       '2026-01-19 09:00:00'),
    (8,  'Omar Haddad',   'omar.haddad@example.com',   'requester', 'Warehouse',   '2026-01-19 09:00:00'),
    (9,  'Nina Patel',    'nina.patel@example.com',    'requester', 'Human Resources', '2026-02-09 09:00:00'),
    (10, 'Alex Roy',      'alex.roy@example.com',      'requester', 'Operations',  '2026-02-09 09:00:00'),
    (11, 'Grace Liu',     'grace.liu@example.com',     'requester', 'Finance',     '2026-03-09 09:00:00'),
    (12, 'Ben Carter',    'ben.carter@example.com',    'requester', 'Sales',       '2026-03-09 09:00:00');

INSERT INTO categories (id, name, description) VALUES
    (1, 'Authentication', 'Login, MFA, SSO, and password issues'),
    (2, 'Network',        'VPN, Wi-Fi, LAN, and connectivity'),
    (3, 'Hardware',       'Laptops, printers, peripherals'),
    (4, 'Software',       'Installed applications and updates'),
    (5, 'Email',          'Mailbox, calendar, and mail flow'),
    (6, 'Application',    'Business applications and integrations'),
    (7, 'Account',        'Account provisioning and access requests');

-- Response / resolution targets in clock hours (see README: a production
-- helpdesk would usually count business hours instead).
INSERT INTO sla_policies (priority, response_hours, resolution_hours, description) VALUES
    ('P1', 1,  4,  'Critical: service down or many users blocked'),
    ('P2', 4,  8,  'High: one team or key user blocked'),
    ('P3', 8,  24, 'Medium: workaround exists'),
    ('P4', 24, 72, 'Low: request or minor issue');

INSERT INTO tickets (id, subject, requester_id, assignee_id, category_id, priority,
                     status, created_at, first_response_at, resolved_at, closed_at,
                     due_at, reopened_count, csat_score) VALUES
    (1, 'VPN down for the whole branch office', 5, 1, 2, 'P1', 'resolved',
     '2026-11-30 09:00:00', '2026-11-30 09:30:00', '2026-11-30 12:00:00', NULL, '2026-11-30 13:00:00', 0, 5),
    (2, 'Locked out after MFA phone change', 6, 2, 1, 'P2', 'resolved',
     '2026-11-30 10:00:00', '2026-11-30 11:00:00', '2026-11-30 15:00:00', NULL, '2026-11-30 18:00:00', 0, 4),
    (3, 'Outlook calendar invites not sending', 7, 3, 5, 'P3', 'resolved',
     '2026-12-01 09:00:00', '2026-12-01 13:00:00', '2026-12-02 05:00:00', NULL, '2026-12-02 09:00:00', 0, 5),
    (4, 'Laptop battery swelling', 8, 4, 3, 'P2', 'resolved',
     '2026-12-01 11:00:00', '2026-12-01 13:00:00', '2026-12-02 17:00:00', NULL, '2026-12-01 19:00:00', 1, 3),
    (5, 'App closes with error on export', 9, 1, 6, 'P3', 'resolved',
     '2026-12-02 09:30:00', '2026-12-02 15:30:00', '2026-12-03 03:30:00', NULL, '2026-12-03 09:30:00', 0, 4),
    (6, 'New hire account setup for Monday', 10, 2, 7, 'P4', 'resolved',
     '2026-12-02 13:00:00', '2026-12-02 23:00:00', '2026-12-04 15:00:00', NULL, '2026-12-05 13:00:00', 0, 5),
    (7, 'Wi-Fi drops in the meeting room', 11, 3, 2, 'P3', 'closed',
     '2026-12-03 10:00:00', '2026-12-03 13:00:00', '2026-12-04 08:00:00', '2026-12-05 08:00:00', '2026-12-04 10:00:00', 1, 4),
    (8, 'Printer on third floor jammed', 12, 4, 3, 'P4', 'closed',
     '2026-12-03 14:00:00', '2026-12-04 10:00:00', '2026-12-06 02:00:00', '2026-12-07 02:00:00', '2026-12-06 14:00:00', 0, NULL),
    (9, 'Password reset loop, still locked out', 5, 2, 1, 'P3', 'resolved',
     '2026-12-07 09:00:00', '2026-12-07 11:00:00', '2026-12-07 15:00:00', NULL, '2026-12-08 09:00:00', 0, 5),
    (10, 'Teams audio cuts out on calls', 6, 1, 4, 'P3', 'resolved',
     '2026-12-07 11:00:00', '2026-12-07 16:00:00', '2026-12-08 13:00:00', NULL, '2026-12-08 11:00:00', 0, 3),
    (11, 'Order sync API failing with 500 errors', 7, 1, 6, 'P2', 'resolved',
     '2026-12-08 08:30:00', '2026-12-08 09:30:00', '2026-12-08 15:30:00', NULL, '2026-12-08 16:30:00', 0, 5),
    (12, 'External monitor flickering', 8, 4, 3, 'P4', 'resolved',
     '2026-12-08 13:00:00', '2026-12-09 01:00:00', '2026-12-10 05:00:00', NULL, '2026-12-11 13:00:00', 0, 4),
    (13, 'Access to shared mailbox for finance', 9, 3, 5, 'P3', 'resolved',
     '2026-12-09 09:00:00', '2026-12-09 19:00:00', '2026-12-09 21:00:00', NULL, '2026-12-10 09:00:00', 0, 5),
    (14, 'VPN very slow for remote staff', 10, 2, 2, 'P2', 'resolved',
     '2026-12-09 15:00:00', '2026-12-09 18:00:00', '2026-12-10 00:00:00', NULL, '2026-12-09 23:00:00', 0, 4),
    (15, 'SSO login failing for sales team', 11, 3, 1, 'P1', 'resolved',
     '2026-12-10 09:00:00', '2026-12-10 09:30:00', '2026-12-10 12:30:00', NULL, '2026-12-10 13:00:00', 0, 5),
    (16, 'Software licence renewal request', 12, 2, 4, 'P4', 'closed',
     '2026-12-10 13:00:00', '2026-12-10 21:00:00', '2026-12-11 19:00:00', '2026-12-12 19:00:00', '2026-12-13 13:00:00', 0, NULL),
    (17, 'Reporting dashboard query timing out', 5, 1, 6, 'P2', 'resolved',
     '2026-12-14 09:00:00', '2026-12-14 11:00:00', '2026-12-14 15:00:00', NULL, '2026-12-14 17:00:00', 1, 4),
    (18, 'Replacement keyboard for front desk', 6, 4, 3, 'P4', 'resolved',
     '2026-12-14 11:00:00', '2026-12-14 17:00:00', '2026-12-15 15:00:00', NULL, '2026-12-17 11:00:00', 0, 5),
    (19, 'Email rules stopped working', 7, 3, 5, 'P3', 'resolved',
     '2026-12-15 09:30:00', '2026-12-15 16:30:00', '2026-12-16 00:30:00', NULL, '2026-12-16 09:30:00', 0, 4),
    (20, 'Permission change for shared drive', 8, 2, 7, 'P3', 'resolved',
     '2026-12-15 14:00:00', '2026-12-15 17:00:00', '2026-12-16 00:00:00', NULL, '2026-12-16 14:00:00', 0, 5),
    (21, 'Core switch sending interface alerts', 9, 1, 2, 'P1', 'in_progress',
     '2026-12-19 06:00:00', '2026-12-19 06:30:00', NULL, NULL, '2026-12-19 10:00:00', 0, NULL),
    (22, 'Payroll app login failing for HR', 10, 3, 6, 'P2', 'open',
     '2026-12-19 07:30:00', NULL, NULL, NULL, '2026-12-19 15:30:00', 0, NULL),
    (23, 'Locked out after phone replacement', 11, 2, 1, 'P2', 'in_progress',
     '2026-12-18 16:00:00', '2026-12-18 17:00:00', NULL, NULL, '2026-12-19 00:00:00', 0, NULL),
    (24, 'Laptop will not boot, black screen', 12, NULL, 3, 'P3', 'open',
     '2026-12-16 10:00:00', NULL, NULL, NULL, '2026-12-17 10:00:00', 0, NULL),
    (25, 'Outlook search returns no results', 5, 3, 5, 'P3', 'on_hold',
     '2026-12-12 09:00:00', '2026-12-12 14:00:00', NULL, NULL, '2026-12-13 09:00:00', 0, NULL),
    (26, 'New starter laptop and accounts', 6, NULL, 7, 'P4', 'open',
     '2026-12-17 09:00:00', NULL, NULL, NULL, '2026-12-20 09:00:00', 0, NULL),
    (27, 'App update failing on warehouse PCs', 7, 4, 4, 'P3', 'in_progress',
     '2026-12-18 14:00:00', '2026-12-18 16:00:00', NULL, NULL, '2026-12-19 14:00:00', 0, NULL),
    (28, 'Wi-Fi dead zone in dispatch office', 8, 4, 2, 'P3', 'open',
     '2026-12-18 09:00:00', '2026-12-18 13:00:00', NULL, NULL, '2026-12-19 09:00:00', 0, NULL),
    (29, 'Access request: finance folder', 9, 2, 7, 'P4', 'in_progress',
     '2026-12-19 09:00:00', '2026-12-19 10:00:00', NULL, NULL, '2026-12-22 09:00:00', 0, NULL);

