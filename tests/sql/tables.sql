-- The tables of tests/programs/sql_queries_ok.vex, for tools/checks/sql.py.
create table books (
    id integer generated always as identity primary key,
    title text not null,
    subtitle text,
    page_count integer not null,
    price numeric not null
);
insert into books (title, subtitle, page_count, price) values
    ('Dune', null, 612, 12.50),
    ('Notes', 'Draft', 150, 5.00),
    ('Under 100%_!', 'Dreams', 201, 9.99),
    ('1000 days', 'draft', 90, 10.50);

create table loans (
    id bigint primary key,
    copy bytea not null,
    rate double precision not null,
    fee numeric,
    returned boolean not null,
    due date not null,
    opens time,
    printed timestamp not null,
    lent_at timestamptz not null
);
insert into loans values
    (1, '\x005cff', 0.5, null, false, '2027-01-31', '09:30', '2027-01-31 09:30', '2026-12-28 09:30:00.25+00'),
    (3, '\x005cff', 0.5, 3.00, false, '2027-01-31', '09:30', '2027-01-31 09:30', '2026-12-28 09:30:00.25+00');

create table "order" ("group" integer not null, "a' b" integer);
insert into "order" values (1, null), (1, 7), (2, 1);
