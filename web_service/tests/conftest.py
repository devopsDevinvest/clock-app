import sys
from pathlib import Path
from types import SimpleNamespace

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from app import create_app  # noqa: E402

PASSWORD = 'test-password'


@pytest.fixture
def app(tmp_path):
    return create_app({
        'TESTING': True,
        'BCRYPT_LOG_ROUNDS': 4,  # keep password hashing fast in tests
        'SQLALCHEMY_DATABASE_URI': f"sqlite:///{(tmp_path / 'test.db').as_posix()}",
    })


@pytest.fixture
def client(app):
    return app.test_client()


@pytest.fixture
def login(client):
    def _login(email, password=PASSWORD):
        body = client.post('/api/login', json={'email': email, 'password': password}).get_json()
        return SimpleNamespace(
            id=body['userId'],
            role=body['role'],
            company_id=body['companyId'],
            headers={'Authorization': f"Bearer {body['token']}"},
        )
    return _login


@pytest.fixture
def make_company(client, login):
    """Create a trial company with one admin and one worker through the public API."""
    def _make(name):
        company_id = client.post('/api/companies/trial', json={'name': name}).get_json()['id']
        for endpoint, role in (('register-admin', 'admin'), ('register', 'worker')):
            response = client.post(f'/api/{endpoint}', json={
                'first_name': role, 'last_name': name, 'password': PASSWORD,
                'email': f'{role}@{name}.example', 'company_id': company_id,
            })
            assert response.status_code == 201
        return SimpleNamespace(
            id=company_id,
            admin=login(f'admin@{name}.example'),
            worker=login(f'worker@{name}.example'),
        )
    return _make


@pytest.fixture
def superadmin(app, login):
    result = app.test_cli_runner().invoke(
        args=['create-superadmin', '--email', 'root@system.example', '--password', PASSWORD])
    assert result.exit_code == 0, result.output
    return login('root@system.example')
