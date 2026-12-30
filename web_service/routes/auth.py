from flask import request, jsonify
from extensions import db, bcrypt, logging
from models import User, Company
import jwt
from . import auth_bp
from config import config
from utils.auth_helpers import token_required
from datetime import datetime, timedelta
from sqlalchemy import text



@auth_bp.route('/login', methods=['POST'])
def login():
    data = request.get_json(silent=True) or {}
    if not data.get('email') or not data.get('password'):
        return jsonify({'error': 'Email and password are required'}), 400

    # ProxyFix has already resolved the client address from the trusted proxy.
    # Reading X-Forwarded-For here would let clients spoof it and avoid the limit.
    ip = request.remote_addr
    now = datetime.utcnow()
    window_start = now - timedelta(minutes=5)  # 5 minute window

    # Count failed attempts in the last 5 minutes
    recent_attempts = db.session.execute(
        text("""SELECT COUNT(*) FROM login_attempts
        WHERE ip_address = :ip AND attempt_time > :window_start"""),
        {'ip': ip, 'window_start': window_start}
    ).scalar()

    # If rate limited, return specific message
    if recent_attempts >= 10:
        return jsonify({'error': 'Too many failed login attempts. Please wait 5 minutes before trying again.'}), 429

    user = User.query.filter_by(email=data['email']).first()
    if user and bcrypt.check_password_hash(user.password, data['password']):
        # Check if the user's company trial has expired
        company = Company.query.get(user.company_id)
        if company and company.is_expired:
            logging.warning(f'Login denied for {user.email}: Company {company.id} trial has expired on {company.expires_at}')
            return jsonify({
                'error': 'Company trial period has expired. Please contact support to upgrade your account.',
                'expired': True,
                'expires_at': company.expires_at.isoformat() if company.expires_at else None,
                'expired_date': company.expires_at.isoformat() if company.expires_at else None,
                'company_name': company.name,
                'company_id': company.id
            }), 403
        
        token = jwt.encode({
            'user_id': user.id, 
            'company_id': user.company_id, 
            'exp': datetime.utcnow() + timedelta(minutes=60)
        }, config.JWT_SECRET_KEY)
        
        logging.info(f'User {user.first_name} {user.last_name} logged in successfully with role {user.role}')
        return jsonify({
            'token': token, 
            'userId': user.id, 
            'companyId': user.company_id, 
            'role': user.role
        }), 200
    
    # Only failed attempts count towards the limit
    db.session.execute(
        text("""INSERT INTO login_attempts (ip_address, attempt_time)
        VALUES (:ip, :now)"""),
        {'ip': ip, 'now': now}
    )
    db.session.commit()

    logging.warning('Invalid credentials')
    return jsonify({'error': 'Invalid credentials'}), 401

@auth_bp.route('/register', methods=['POST'])
def register():
    data = request.get_json()
    logging.info(f'Received registration data: {{ "first_name": "{data.get("first_name")}", "last_name": "{data.get("last_name")}", "email": "{data.get("email")}", "company_id": "{data.get("company_id")}" }}')
    if not data.get('first_name') or not data.get('last_name') or not data.get('password') or not data.get('email') or not data.get('company_id'):
        logging.warning('First name, last name, password, email, or company ID missing')
        return jsonify({'error': 'First name, last name, password, email, and company ID are required'}), 400

    # Look up by String ID now, not Integer
    company = Company.query.get(data['company_id'])
    if not company:
        logging.warning('Company ID does not exist')
        return jsonify({'error': 'Company ID does not exist'}), 400

    # Check if adding this worker would exceed the company's worker limit
    worker_count = User.query.filter_by(company_id=company.id, role='worker').count()
    if worker_count >= company.worker_limit:
        logging.warning(f'Worker limit ({company.worker_limit}) reached for company {company.id}')
        return jsonify({'error': f'Worker limit ({company.worker_limit}) reached for this company'}), 400

    if User.query.filter_by(first_name=data['first_name'], last_name=data['last_name'], company_id=data['company_id']).first():
        logging.warning('User with the same first name and last name already exists in the company')
        return jsonify({'error': 'User with the same first name and last name already exists in the company'}), 400

    if User.query.filter_by(email=data['email']).first():
        logging.warning('Email already exists')
        return jsonify({'error': 'Email already exists'}), 400

    try:
        hashed_password = bcrypt.generate_password_hash(data['password']).decode('utf-8')
        new_user = User(
            first_name=data['first_name'],
            last_name=data['last_name'],
            email=data['email'],
            password=hashed_password,
            company_id=data['company_id'],
            role='worker',  # Public endpoint: never trust a role sent by the client
            remaining_vacation_days=25
        )
        db.session.add(new_user)
        
        # Add explicit transaction handling with retry logic
        retry_count = 0
        max_retries = 3
        while retry_count < max_retries:
            try:
                db.session.commit()
                break
            except Exception as e:
                db.session.rollback()
                retry_count += 1
                if "database is locked" in str(e) and retry_count < max_retries:
                    logging.warning(f"Database locked, retrying {retry_count}/{max_retries}...")
                    import time
                    time.sleep(1)  # Wait a bit before retrying
                else:
                    raise
                
        logging.info(f'User {data["first_name"]} {data["last_name"]} registered successfully')
        return jsonify({'message': 'User registered successfully'}), 201
    except Exception as e:
        logging.error(f'Error registering user: {e}')
        return jsonify({'error': 'Registration failed'}), 500

@auth_bp.route('/register-admin', methods=['POST'])
def register_admin():
    """Register an admin user for a trial company - no authentication required."""
    data = request.get_json()
    logging.info(f'Received admin registration data for company: {data.get("company_id")}')
    
    # Validate required fields
    required_fields = ['first_name', 'last_name', 'password', 'email', 'company_id']
    for field in required_fields:
        if not data.get(field):
            logging.warning(f'Admin registration missing field: {field}')
            return jsonify({'error': f'{field.replace("_", " ").title()} is required'}), 400

    # Look up the company
    company = Company.query.get(data['company_id'])
    if not company:
        logging.warning(f'Admin registration with invalid company ID: {data["company_id"]}')
        return jsonify({'error': 'Company ID does not exist'}), 400

    # Check if company is expired
    if company.is_expired:
        logging.warning(f'Admin registration attempted for expired company: {company.id}')
        return jsonify({'error': 'Company trial has expired'}), 400

    # Check if email already exists
    if User.query.filter_by(email=data['email']).first():
        logging.warning(f'Admin registration with existing email: {data["email"]}')
        return jsonify({'error': 'Email already exists'}), 400

    # Check if admin already exists for this company
    existing_admin = User.query.filter_by(company_id=company.id, role='admin').first()
    if existing_admin:
        logging.warning(f'Admin already exists for company: {company.id}')
        return jsonify({'error': 'Admin already exists for this company'}), 400

    try:
        hashed_password = bcrypt.generate_password_hash(data['password']).decode('utf-8')
        new_admin = User(
            first_name=data['first_name'],
            last_name=data['last_name'],
            email=data['email'],
            password=hashed_password,
            company_id=data['company_id'],
            role='admin',  # Always create as admin
            remaining_vacation_days=25
        )
        db.session.add(new_admin)
        
        # Add retry logic for database commits
        retry_count = 0
        max_retries = 3
        while retry_count < max_retries:
            try:
                db.session.commit()
                break
            except Exception as e:
                db.session.rollback()
                retry_count += 1
                if "database is locked" in str(e) and retry_count < max_retries:
                    logging.warning(f"Database locked, retrying {retry_count}/{max_retries}...")
                    import time
                    time.sleep(1)
                else:
                    raise
        
        # Generate JWT token for immediate login
        token = jwt.encode({
            'user_id': new_admin.id, 
            'company_id': new_admin.company_id, 
            'exp': datetime.utcnow() + timedelta(minutes=60)
        }, config.JWT_SECRET_KEY)
        
        logging.info(f'Admin {data["first_name"]} {data["last_name"]} registered successfully for company {company.id}')
        return jsonify({
            'message': 'Admin registered successfully',
            'token': token,
            'userId': new_admin.id,
            'companyId': new_admin.company_id,
            'role': new_admin.role,
            'first_name': new_admin.first_name,
            'last_name': new_admin.last_name,
            'email': new_admin.email
        }), 201
    except Exception as e:
        logging.error(f'Error registering admin: {e}')
        return jsonify({'error': 'Registration failed'}), 500
