import pytest

from conftest import PASSWORD


@pytest.mark.parametrize('role', ['admin', 'superadmin'])
def test_registration_ignores_role_from_client(client, login, make_company, role):
    company = make_company('acme')
    response = client.post('/api/register', json={
        'first_name': 'Eve', 'last_name': 'Smith', 'email': 'eve@acme.example',
        'password': PASSWORD, 'company_id': company.id, 'role': role,
    })
    assert response.status_code == 201
    assert login('eve@acme.example').role == 'worker'


def test_second_admin_cannot_self_register(client, make_company):
    company = make_company('acme')
    response = client.post('/api/register-admin', json={
        'first_name': 'Eve', 'last_name': 'Smith', 'email': 'eve@acme.example',
        'password': PASSWORD, 'company_id': company.id,
    })
    assert response.status_code == 400


def test_worker_limit_applies_to_registration(client, make_company):
    company = make_company('acme')  # trial limit is 5 and one worker exists
    statuses = [client.post('/api/register', json={
        'first_name': f'Worker{n}', 'last_name': 'Test', 'email': f'{n}@acme.example',
        'password': PASSWORD, 'company_id': company.id, 'role': 'admin',
    }).status_code for n in range(5)]
    assert statuses == [201, 201, 201, 201, 400]


def test_login_requires_credentials(client):
    assert client.post('/api/login', json={}).status_code == 400


def test_failed_logins_are_limited_even_with_spoofed_address(client, make_company):
    make_company('acme')
    # The proxy appends the real address last. Everything before it is client-controlled.
    def attempt(n, password):
        return client.post('/api/login', json={'email': 'admin@acme.example', 'password': password},
                           headers={'X-Forwarded-For': f'10.0.0.{n}, 203.0.113.7',
                                    'X-Real-IP': f'10.0.0.{n}'}).status_code

    assert [attempt(n, 'wrong') for n in range(10)] == [401] * 10
    assert attempt(11, PASSWORD) == 429


def test_successful_logins_do_not_count_towards_limit(client, make_company):
    make_company('acme')
    for _ in range(12):
        response = client.post('/api/login', json={'email': 'admin@acme.example', 'password': PASSWORD})
        assert response.status_code == 200


def test_endpoints_require_token(client):
    assert client.get('/api/users').status_code == 403
