from flask import request, jsonify
from extensions import db, logging
from models import User
from . import users_bp
from utils.auth_helpers import token_required, can_manage_user, can_access_user

@users_bp.route('', methods=['GET'])
@token_required
def get_users(current_user):
    company_id = request.args.get('company_id')
    
    # Superadmin can see any company's users when company_id is provided
    if company_id and current_user.role == 'superadmin':
        users = User.query.filter_by(company_id=company_id).all()
        
    # All other users can see users from their own company
    else:
        users = User.query.filter_by(company_id=current_user.company_id).all()
    
    return jsonify([{
        'id': user.id,
        'first_name': user.first_name,
        'last_name': user.last_name,
        'email': user.email,
        'role': user.role
    } for user in users]), 200

@users_bp.route('/me', methods=['GET'])
@token_required
def get_current_user(current_user):
    """Endpoint to get the current user's information"""
    return jsonify({
        'id': current_user.id,
        'first_name': current_user.first_name,
        'last_name': current_user.last_name,
        'email': current_user.email,
        'role': current_user.role,
        'company_id': current_user.company_id
    }), 200

@users_bp.route('/<int:user_id>', methods=['DELETE'])
@token_required
def delete_user(current_user, user_id):
    user = User.query.get(user_id)
    if not user:
        return jsonify({'error': 'User not found'}), 404

    if not can_manage_user(current_user, user):
        return jsonify({'error': 'Access denied'}), 403

    if user.role != 'worker':
        return jsonify({'error': 'Cannot delete admin users'}), 403

    try:
        # Delete associated work times and schedules first
        from models import WorkTime, WorkSchedule
        WorkTime.query.filter_by(user_id=user_id).delete()
        WorkSchedule.query.filter_by(user_id=user_id).delete()
        # Then delete the user
        db.session.delete(user)
        db.session.commit()
        logging.info(f'Deleted user {user_id}')
        return jsonify({'message': 'User deleted successfully'}), 200
    except Exception as e:
        db.session.rollback()
        logging.error(f'Error deleting user: {e}')
        return jsonify({'error': 'Failed to delete user'}), 500

@users_bp.route('/<int:user_id>/role', methods=['PUT'])
@token_required
def update_user_role(current_user, user_id):
    if current_user.role != 'superadmin':
        return jsonify({'error': 'Admin access required'}), 403

    data = request.get_json()
    user = User.query.get(user_id)
    if not user:
        return jsonify({'error': 'User not found'}), 404

    role = data.get('role')
    if role not in ['worker', 'admin', 'superadmin']:
        return jsonify({'error': 'Invalid role'}), 400

    user.role = role
    db.session.commit()
    return jsonify({'message': 'User role updated successfully'}), 200

@users_bp.route('/<int:user_id>/remaining_vacation_days', methods=['GET'])
@token_required
def get_user_remaining_vacation_days(current_user, user_id):
    user = User.query.get(user_id)
    if not user:
        return jsonify({'error': 'User not found'}), 404

    if not can_access_user(current_user, user):
        return jsonify({'error': 'Access denied'}), 403
    
    # Get the year from the query parameters, default to the current year
    import datetime
    year = request.args.get('year', datetime.datetime.now().year)

    # Calculate remaining vacation days for the specified year
    from utils.vacation_helpers import update_remaining_vacation_days
    update_remaining_vacation_days(user_id, year)

    return jsonify({'remaining_vacation_days': user.remaining_vacation_days}), 200

@users_bp.route('/<int:user_id>/vacation_days', methods=['PUT'])
@token_required
def update_user_vacation_days(current_user, user_id):
    user = User.query.get(user_id)
    if not user:
        return jsonify({'error': 'User not found'}), 404

    if not can_manage_user(current_user, user):
        return jsonify({'error': 'Access denied'}), 403

    data = request.get_json()
    if 'remaining_vacation_days' not in data:
        return jsonify({'error': 'Remaining vacation days value is required'}), 400
    
    user.remaining_vacation_days = data['remaining_vacation_days']
    db.session.commit()
    return jsonify({'message': 'Remaining vacation days updated successfully'}), 200

@users_bp.route('/<int:user_id>', methods=['PUT'])
@token_required
def update_user(current_user, user_id):
    """Update a user's email and/or password"""
    # Only superadmins can update any user, admins can only update users in their company
    user = User.query.get(user_id)
    if not user:
        return jsonify({'error': 'User not found'}), 404
        
    if not can_manage_user(current_user, user):
        return jsonify({'error': 'Access denied'}), 403
    
    data = request.get_json()
    
    # Update fields if provided in the request
    if 'email' in data and data['email']:
        # Check if email is already in use by another user
        existing_user = User.query.filter(User.email == data['email'], User.id != user_id).first()
        if existing_user:
            return jsonify({'error': 'Email already in use'}), 400
        user.email = data['email']
    
    if 'password' in data and data['password']:
        from utils.auth_helpers import hash_password
        user.password = hash_password(data['password'])
        
    try:
        db.session.commit()
        logging.info(f'Updated user {user_id}')
        return jsonify({'message': 'User updated successfully'}), 200
    except Exception as e:
        db.session.rollback()
        logging.error(f'Error updating user: {e}')
        return jsonify({'error': f'Failed to update user: {str(e)}'}), 500

@users_bp.route('', methods=['POST'])
@token_required
def add_user(current_user):
    """Add a new user to the company"""
    # Only admins and superadmins can add users
    if current_user.role not in ['admin', 'superadmin']:
        return jsonify({'error': 'Admin access required'}), 403
    
    data = request.get_json()
    if not data:
        return jsonify({'error': 'No data provided'}), 400
    
    # Validate required fields
    required_fields = ['first_name', 'last_name', 'email', 'password']
    for field in required_fields:
        if not data.get(field):
            return jsonify({'error': f'{field} is required'}), 400
    
    # Get role, default to 'worker'
    role = data.get('role', 'worker')
    if role not in ['admin', 'worker']:
        return jsonify({'error': 'Invalid role. Must be admin or worker'}), 400
    
    # Only admins and superadmins can create admin users
    if role == 'admin' and current_user.role not in ['admin', 'superadmin']:
        return jsonify({'error': 'Only admins and superadmins can create admin users'}), 403
    
    # Check if email already exists
    existing_user = User.query.filter_by(email=data['email']).first()
    if existing_user:
        return jsonify({'error': 'Email already exists'}), 400
    
    # For superadmins, allow specifying company_id, otherwise use current user's company
    if current_user.role == 'superadmin' and data.get('company_id'):
        company_id = data['company_id']
    else:
        company_id = current_user.company_id
    
    try:
        # Import the auth helpers for password hashing
        from utils.auth_helpers import hash_password
        
        # Create new user
        new_user = User(
            first_name=data['first_name'],
            last_name=data['last_name'],
            email=data['email'],
            password=hash_password(data['password']),
            company_id=company_id,
            role=role,
            remaining_vacation_days=data.get('remaining_vacation_days', 25)  # Default 25 days
        )
        
        db.session.add(new_user)
        db.session.commit()
        
        logging.info(f'Created new user {new_user.id} ({new_user.email}) with role {role} for company {company_id}')
        
        return jsonify({
            'id': new_user.id,
            'first_name': new_user.first_name,
            'last_name': new_user.last_name,
            'email': new_user.email,
            'role': new_user.role,
            'company_id': new_user.company_id,
            'message': 'User created successfully'
        }), 201
        
    except Exception as e:
        db.session.rollback()
        logging.error(f'Error creating user: {e}')
        return jsonify({'error': f'Failed to create user: {str(e)}'}), 500
