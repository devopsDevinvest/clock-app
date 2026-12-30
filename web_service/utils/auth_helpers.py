from functools import wraps
from flask import request, jsonify
from extensions import logging, db
from models import User
import jwt
from config import config
import time

# In-memory store of invalidated tokens - in a production environment,
# this would be stored in Redis or a similar distributed cache
invalidated_tokens = {}

def token_required(f):
    @wraps(f)
    def decorated(*args, **kwargs):
        token = request.headers.get('Authorization')
        if not token:
            logging.warning('Token is missing!')
            return jsonify({'message': 'Token is missing!'}), 403
        
        # Add retry logic for database operations
        retry_count = 0
        max_retries = 3
        
        while retry_count < max_retries:
            try:
                # More robust token extraction
                if ' ' in token:
                    # Format is "Bearer <token>" or similar
                    token = token.split(" ", 1)[1]  # Split on first space only
                else:
                    # Token was sent without a prefix
                    pass  # Just use the token as is
                
                # Check if token has been invalidated (logged out)
                if token in invalidated_tokens:
                    logging.warning('Using invalidated token')
                    return jsonify({'message': 'Token has been invalidated. Please login again.'}), 401
                
                data = jwt.decode(token, config.JWT_SECRET_KEY, algorithms=["HS256"])
                
                # Clean up expired tokens from the invalidated list while we're here
                current_time = time.time()
                tokens_to_remove = [t for t, exp in list(invalidated_tokens.items()) if exp < current_time]
                for t in tokens_to_remove:
                    invalidated_tokens.pop(t, None)
                
                # Wrap the database query in a retry loop
                inner_retry = 0
                current_user = None
                
                while inner_retry < max_retries:
                    try:
                        current_user = User.query.filter_by(id=data['user_id']).first()
                        break
                    except Exception as db_error:
                        if "database is locked" in str(db_error) and inner_retry < max_retries - 1:
                            inner_retry += 1
                            logging.warning(f"Database locked during token validation, retrying {inner_retry}/{max_retries}")
                            time.sleep(0.5 * inner_retry)  # Incremental backoff
                        else:
                            raise
                
                if not current_user:
                    logging.warning('User not found for token!')
                    return jsonify({'message': 'Token is invalid!'}), 403
                
                # Check if the user's company has expired
                from models import Company
                company = Company.query.get(current_user.company_id)
                if company and company.is_expired:
                    logging.warning(f'API access denied for expired company: {company.name} (ID: {company.id})')
                    return jsonify({
                        'message': 'Company trial has expired',
                        'company_expired': True,
                        'company_name': company.name,
                        'company_id': company.id,
                        'expired_date': company.expires_at.isoformat() if company.expires_at else None
                    }), 403
                    
                return f(current_user, *args, **kwargs)
                
            except IndexError as e:
                logging.error(f'Token format error: {e}')
                return jsonify({'message': 'Invalid token format!'}), 403
            except jwt.ExpiredSignatureError:
                logging.error('Token has expired')
                return jsonify({'message': 'Token has expired!'}), 403
            except jwt.InvalidTokenError as e:
                logging.error(f'Invalid token: {e}')
                return jsonify({'message': 'Token is invalid!'}), 403
            except Exception as e:
                retry_count += 1
                if "database is locked" in str(e) and retry_count < max_retries:
                    logging.warning(f"Database issue in token validation, retrying {retry_count}/{max_retries}")
                    time.sleep(0.5 * retry_count)  # Incremental backoff
                else:
                    logging.error(f'Token validation error: {e}')
                    return jsonify({'message': 'Authentication error!'}), 403
                    
        # If we got here, we've exhausted our retries
        logging.error("Token validation failed after maximum retries")
        return jsonify({'message': 'Authentication failed due to database issues!'}), 503
    return decorated

def can_manage_user(current_user, user):
    """True if current_user may administer user: superadmins everywhere, admins
    in their own company but never over a superadmin."""
    if current_user.role == 'superadmin':
        return True
    return (current_user.role == 'admin'
            and user.role != 'superadmin'
            and current_user.company_id == user.company_id)

def can_access_user(current_user, user):
    """True if current_user is user, or may administer them."""
    return current_user.id == user.id or can_manage_user(current_user, user)

def hash_password(password):
    """Hash a password using bcrypt - matches the registration implementation exactly"""
    from extensions import bcrypt
    # Ensure password is encoded as bytes if it's a string
    if isinstance(password, str):
        password = password.encode('utf-8')
    return bcrypt.generate_password_hash(password).decode('utf-8')

# Add a function to help manage database transactions with retry logic
def safe_commit(session=None):
    """Commit database changes with retry logic for locked database"""
    if session is None:
        session = db.session
        
    retry_count = 0
    max_retries = 3
    
    while retry_count < max_retries:
        try:
            session.commit()
            return True
        except Exception as e:
            session.rollback()
            retry_count += 1
            if "database is locked" in str(e) and retry_count < max_retries:
                logging.warning(f"Database locked during commit, retrying {retry_count}/{max_retries}")
                time.sleep(0.5 * retry_count)  # Incremental backoff
            else:
                logging.error(f"Database commit error: {e}")
                raise
                
    return False
