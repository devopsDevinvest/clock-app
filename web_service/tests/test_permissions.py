import pytest

DATE = '2026-01-02'
SHIFT = {'startTime': '08:00', 'endTime': '17:00'}


@pytest.fixture
def acme(make_company):
    return make_company('acme')


@pytest.fixture
def other(make_company):
    return make_company('other')


def cross_company_requests(target):
    return [
        ('GET', f'/api/work_schedules?user_id={target}', None),
        ('PUT', f'/api/work_schedules/{target}/{DATE}', SHIFT),
        ('DELETE', f'/api/work_schedules/{target}/{DATE}', None),
        ('GET', f'/api/users/{target}/remaining_vacation_days', None),
        ('PUT', f'/api/users/{target}/vacation_days', {'remaining_vacation_days': 0}),
        ('PUT', f'/api/users/{target}', {'password': 'taken-over'}),
        ('DELETE', f'/api/users/{target}', None),
    ]


def test_admin_cannot_reach_another_company(client, acme, other):
    client.put(f'/api/work_schedules/{other.worker.id}/{DATE}', headers=other.admin.headers, json=SHIFT)
    for method, url, body in cross_company_requests(other.worker.id):
        response = client.open(url, method=method, headers=acme.admin.headers, json=body)
        assert response.status_code == 403, f'{method} {url}'

    # Nothing changed for the other company
    schedule = client.get(f'/api/work_schedules?user_id={other.worker.id}&year=2026',
                          headers=other.admin.headers).get_json()
    assert [s['date'] for s in schedule] == [DATE]


def test_pdf_summary_does_not_leak_user_from_another_company(client, acme, other):
    body = client.get(f'/api/work_times/pdf_summary?user_id={other.worker.id}'
                      '&start_date=2026-01-01&end_date=2026-01-31', headers=acme.admin.headers).get_json()
    assert 'user' not in body


def test_admin_manages_own_company(client, acme):
    worker, headers = acme.worker.id, acme.admin.headers
    assert client.put(f'/api/work_schedules/{worker}/{DATE}', headers=headers, json=SHIFT).status_code == 200
    assert client.put(f'/api/users/{worker}/vacation_days', headers=headers,
                      json={'remaining_vacation_days': 20}).status_code == 200
    assert client.delete(f'/api/users/{worker}', headers=headers).status_code == 200


def test_worker_edits_own_schedule_but_only_views_colleagues(client, acme):
    own, colleague, headers = acme.worker.id, acme.admin.id, acme.worker.headers
    assert client.put(f'/api/work_schedules/{own}/{DATE}', headers=headers, json=SHIFT).status_code == 200
    assert client.delete(f'/api/work_schedules/{own}/{DATE}', headers=headers).status_code == 200
    assert client.get(f'/api/work_schedules?user_id={colleague}', headers=headers).status_code == 200
    assert client.put(f'/api/work_schedules/{colleague}/{DATE}', headers=headers, json=SHIFT).status_code == 403
    assert client.delete(f'/api/work_schedules/{colleague}/{DATE}', headers=headers).status_code == 403


def test_deleting_vacation_restores_the_day(client, acme):
    url, headers = f'/api/work_schedules/{acme.worker.id}/{DATE}', acme.admin.headers
    remaining = lambda: client.get(f'/api/users/{acme.worker.id}/remaining_vacation_days?year=2026',
                                   headers=headers).get_json()['remaining_vacation_days']
    client.put(url, headers=headers, json={**SHIFT, 'type': 'vacation'})
    assert remaining() == 24
    assert client.delete(url, headers=headers).status_code == 200
    assert remaining() == 25


def test_only_superadmin_manages_companies_and_roles(client, acme, superadmin):
    role_url = f'/api/users/{acme.worker.id}/role'
    assert client.get('/api/companies', headers=acme.admin.headers).status_code == 403
    assert client.put(role_url, headers=acme.admin.headers, json={'role': 'admin'}).status_code == 403

    assert client.get('/api/companies', headers=superadmin.headers).status_code == 200
    assert client.put(role_url, headers=superadmin.headers, json={'role': 'owner'}).status_code == 400
    assert client.put(role_url, headers=superadmin.headers, json={'role': 'admin'}).status_code == 200


def test_company_admin_cannot_take_over_superadmin(client, acme, superadmin):
    # Someone who knows the internal company's ID can still claim its admin account
    token = client.post('/api/register-admin', json={
        'first_name': 'Eve', 'last_name': 'Smith', 'email': 'eve@example.com',
        'password': 'test-password', 'company_id': superadmin.company_id,
    }).get_json()['token']
    response = client.put(f'/api/users/{superadmin.id}', json={'password': 'taken-over'},
                          headers={'Authorization': f'Bearer {token}'})
    assert response.status_code == 403
