import pytest


@pytest.fixture
def acme(make_company):
    return make_company('acme')


def create_year(client, company, year, evening=1.5):
    response = client.post('/api/years', headers=company.admin.headers, json={
        'year': year,
        'obTypeConfigs': [
            {'code': 'OB1', 'baseMultiplier': 1.0,
             'timeRanges': [{'startTime': '18:00', 'endTime': '23:59', 'multiplier': evening}]},
            {'code': 'OB2', 'baseMultiplier': 1.0,
             'timeRanges': [{'startTime': '12:00', 'endTime': '23:59', 'multiplier': 2.0}]},
            {'code': 'OB3', 'baseMultiplier': 2.0, 'timeRanges': []},
        ],
    })
    assert response.status_code == 201
    return response.get_json()['id']


def work(client, company, start, end):
    response = client.post('/api/work_times', headers=company.worker.headers,
                           json={'clockIn': start, 'clockOut': end})
    assert response.status_code == 201
    return response.get_json()['payType']


def summary(client, company, year, month):
    return client.get(f'/api/work_times/summary?year={year}&month={month}',
                      headers=company.worker.headers).get_json()


def test_shift_is_split_where_the_rate_changes(client, acme):
    create_year(client, acme, 2026)
    # Monday 14-20: four hours at 1.0 and two at 1.5
    assert work(client, acme, '2026-03-02 14:00', '2026-03-02 20:00') == 'OB1'
    result = summary(client, acme, 2026, 3)
    assert result['total_time'] == pytest.approx(7.0)
    assert result['ob1_time'] == pytest.approx(2.0)


def test_weekends_use_their_own_types(client, acme):
    create_year(client, acme, 2026)
    assert work(client, acme, '2026-03-07 10:00', '2026-03-07 14:00') == 'OB2'
    assert work(client, acme, '2026-03-08 10:00', '2026-03-08 14:00') == 'OB3'
    result = summary(client, acme, 2026, 3)
    assert result['ob2_time'] == pytest.approx(2.0)
    assert result['ob3_time'] == pytest.approx(4.0)
    assert result['total_time'] == pytest.approx(2 + 2 * 2.0 + 4 * 2.0)


def test_each_year_uses_its_own_rules(client, acme):
    create_year(client, acme, 2025, evening=1.5)
    create_year(client, acme, 2026, evening=3.0)
    work(client, acme, '2025-03-03 18:00', '2025-03-03 20:00')
    work(client, acme, '2026-03-02 18:00', '2026-03-02 20:00')
    assert summary(client, acme, 2025, 3)['total_time'] == pytest.approx(3.0)
    assert summary(client, acme, 2026, 3)['total_time'] == pytest.approx(6.0)


def test_changing_the_calendar_reclassifies_shifts_through_new_years_eve(client, acme):
    year_id = create_year(client, acme, 2026)
    assert work(client, acme, '2026-12-31 08:00', '2026-12-31 12:00') == 'OB1'
    response = client.put(f'/api/years/{year_id}', headers=acme.admin.headers, json={
        'obTypeConfigs': [], 'publicHolidays': [{'date': '2026-12-31', 'type': 'OB3'}],
    })
    assert response.status_code == 200
    times = client.get('/api/work_times', headers=acme.worker.headers).get_json()
    assert [t['payType'] for t in times] == ['OB3']
