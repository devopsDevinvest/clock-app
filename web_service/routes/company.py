from flask import request, jsonify
from extensions import db, logging
from models import Company, User, WorkTime, WorkSchedule, Year, Holiday, HolidayType, TimeRange
from . import company_bp
from utils.auth_helpers import token_required
import traceback
import uuid

@company_bp.route('', methods=['POST'])
@token_required
def create_company(current_user):
    
    """Create a new company with a generated ID."""
    logging.info(f"POST /companies endpoint called by {current_user.email}")
    
    # Check if user is superadmin
    if current_user.role != 'superadmin':
        logging.warning(f"Non-superadmin user ({current_user.email}) attempted to create company")
        return jsonify({'error': 'Superadmin access required'}), 403
    
    # Get and validate request data
    data = request.get_json()
    if not data:
        logging.error("No JSON data received in request body")
        return jsonify({'error': 'No data provided'}), 400
    
    name = data.get('name')
    logging.info(f"Attempting to create company with name: {name}")
    
    if not name:
        logging.warning("Company creation attempted with empty name")
        return jsonify({'error': 'Company name is required'}), 400
    
    try:
        # Generate company ID
        company_id = uuid.uuid4().hex[:8].upper()
        logging.info(f"Generated company ID: {company_id}")
        
        # Get worker limit or use default
        worker_limit = data.get('worker_limit', 5)
        
        # Create new company with trial period
        new_company = Company(id=company_id, name=name, worker_limit=worker_limit)
        
        # Set up 30-day trial by default
        trial_days = data.get('trial_days', 30)  # Allow custom trial period, default 30 days
        new_company.set_trial_period(trial_days)
        
        db.session.add(new_company)
        db.session.commit()
        
        logging.info(f"Company created successfully: {company_id} - {name} with {trial_days}-day trial (expires: {new_company.expires_at})")
        return jsonify({
            'id': company_id,
            'name': name,
            'worker_limit': worker_limit,
            'is_trial': new_company.is_trial,
            'expires_at': new_company.expires_at.isoformat() if new_company.expires_at else None,
            'days_until_expiry': new_company.days_until_expiry,
            'message': f'Company created successfully with {trial_days}-day trial'
        }), 201
    except Exception as e:
        db.session.rollback()
        stack_trace = traceback.format_exc()
        logging.error(f"Error creating company: {str(e)}\n{stack_trace}")
        return jsonify({'error': f'Failed to create company: {str(e)}'}), 500

@company_bp.route('', methods=['GET'])
@token_required
def get_companies(current_user):
    """Get all companies - superadmin only."""
    logging.info(f"GET /companies endpoint called by {current_user.email}")
    
    if current_user.role != 'superadmin':
        logging.warning(f"Non-superadmin user ({current_user.email}) attempted to list companies")
        return jsonify({'error': 'Superadmin access required'}), 403

    try:
        companies = Company.query.all()
        result = [{
            'id': c.id, 
            'name': c.name, 
            'worker_limit': c.worker_limit,
            'is_trial': c.is_trial,
            'expires_at': c.expires_at.isoformat() if c.expires_at else None,
            'days_until_expiry': c.days_until_expiry,
            'is_expired': c.is_expired
        } for c in companies]
        logging.info(f"Found {len(result)} companies")
        return jsonify(result), 200
    except Exception as e:
        logging.error(f"Error fetching companies: {str(e)}")
        return jsonify({'error': f'Failed to fetch companies: {str(e)}'}), 500

@company_bp.route('/<company_id>', methods=['GET'])
def get_company(company_id):
    """Get a specific company by ID."""
    try:
        # Log the exact company ID being requested for debugging
        logging.info(f"GET /companies/{company_id} endpoint called")
        
        # Normalize the company ID by removing whitespace but DON'T change case
        company_id_clean = str(company_id).strip()
        
        # First try exact match
        company = Company.query.get(company_id_clean)
        
        # If not found, try uppercase version
        if not company:
            company = Company.query.get(company_id_clean.upper())
            
        # If still not found, try with filter_by for more flexibility
        if not company:
            company = Company.query.filter_by(id=company_id_clean).first()
            if not company:
                company = Company.query.filter_by(id=company_id_clean.upper()).first()
        
        if company:
            logging.info(f"Found company: {company.name} with ID: {company.id}")
            return jsonify({
                'id': company.id,
                'name': company.name,
                'worker_limit': company.worker_limit,
                'logo_path': getattr(company, 'logo_path', None),
                'is_trial': company.is_trial,
                'expires_at': company.expires_at.isoformat() if company.expires_at else None,
                'days_until_expiry': company.days_until_expiry,
                'is_expired': company.is_expired
            }), 200
        else:
            logging.warning(f"Company with ID '{company_id}' not found")
            return jsonify({'error': 'Company not found', 'requested_id': company_id}), 404
            
    except Exception as e:
        logging.error(f"Error retrieving company {company_id}: {str(e)}")
        traceback.print_exc()
        return jsonify({'error': f'Database error: {str(e)}'}), 500

@company_bp.route('/<company_id>/worker_limit', methods=['PUT'])
@token_required
def update_worker_limit(current_user, company_id):
    """Update the worker limit for a company - superadmin only."""
    logging.info(f"PUT /companies/{company_id}/worker_limit endpoint called by {current_user.email}")
    
    # Check if user is superadmin
    if current_user.role != 'superadmin':
        logging.warning(f"Non-superadmin user ({current_user.email}) attempted to update worker limit")
        return jsonify({'error': 'Superadmin access required'}), 403
    
    # Get and validate request data
    data = request.get_json()
    if not data or 'worker_limit' not in data:
        return jsonify({'error': 'Worker limit is required'}), 400
    
    worker_limit = data.get('worker_limit')
    if not isinstance(worker_limit, int) or worker_limit < 1:
        return jsonify({'error': 'Worker limit must be a positive integer'}), 400
    
    try:
        company = Company.query.get(company_id)
        if not company:
            return jsonify({'error': 'Company not found'}), 404
        
        company.worker_limit = worker_limit
        db.session.commit()
        
        logging.info(f"Updated worker limit for company {company_id} to {worker_limit}")
        return jsonify({
            'id': company_id,
            'name': company.name,
            'worker_limit': worker_limit,
            'message': 'Worker limit updated successfully'
        }), 200
    except Exception as e:
        db.session.rollback()
        logging.error(f"Error updating worker limit: {str(e)}")
        return jsonify({'error': f'Failed to update worker limit: {str(e)}'}), 500

@company_bp.route('/<company_id>/convert_to_paid', methods=['PUT'])
@token_required
def convert_company_to_paid(current_user, company_id):
    """Convert a company from trial to paid - superadmin only."""
    logging.info(f"PUT /companies/{company_id}/convert_to_paid endpoint called by {current_user.email}")
    
    # Check if user is superadmin
    if current_user.role != 'superadmin':
        logging.warning(f"Non-superadmin user ({current_user.email}) attempted to convert company to paid")
        return jsonify({'error': 'Superadmin access required'}), 403
    
    try:
        company = Company.query.get(company_id)
        if not company:
            return jsonify({'error': 'Company not found'}), 404
        
        company.convert_to_paid()
        db.session.commit()
        
        logging.info(f"Converted company {company_id} ({company.name}) to paid account")
        return jsonify({
            'id': company_id,
            'name': company.name,
            'is_trial': company.is_trial,
            'expires_at': company.expires_at,
            'message': 'Company successfully converted to paid account'
        }), 200
    except Exception as e:
        db.session.rollback()
        logging.error(f"Error converting company to paid: {str(e)}")
        return jsonify({'error': f'Failed to convert company: {str(e)}'}), 500

@company_bp.route('/<company_id>/extend_trial', methods=['PUT'])
@token_required
def extend_company_trial(current_user, company_id):
    """Extend a company's trial period - superadmin only."""
    logging.info(f"PUT /companies/{company_id}/extend_trial endpoint called by {current_user.email}")
    
    # Check if user is superadmin
    if current_user.role != 'superadmin':
        logging.warning(f"Non-superadmin user ({current_user.email}) attempted to extend trial")
        return jsonify({'error': 'Superadmin access required'}), 403
    
    # Get and validate request data
    data = request.get_json()
    if not data or 'days' not in data:
        return jsonify({'error': 'Number of days is required'}), 400
    
    days = data.get('days')
    if not isinstance(days, int) or days < 1:
        return jsonify({'error': 'Days must be a positive integer'}), 400
    
    try:
        company = Company.query.get(company_id)
        if not company:
            return jsonify({'error': 'Company not found'}), 404
        
        company.set_trial_period(days)
        db.session.commit()
        
        logging.info(f"Extended trial for company {company_id} ({company.name}) by {days} days")
        return jsonify({
            'id': company_id,
            'name': company.name,
            'is_trial': company.is_trial,
            'expires_at': company.expires_at.isoformat() if company.expires_at else None,
            'days_until_expiry': company.days_until_expiry,
            'message': f'Trial extended by {days} days'
        }), 200
    except Exception as e:
        db.session.rollback()
        logging.error(f"Error extending trial: {str(e)}")
        return jsonify({'error': f'Failed to extend trial: {str(e)}'}), 500

@company_bp.route('/trial', methods=['POST'])
def create_trial_company():
    """Create a new trial company - no authentication required."""
    logging.info("POST /companies/trial endpoint called")
    
    # Get and validate request data
    data = request.get_json()
    if not data:
        logging.error("No JSON data received in request body")
        return jsonify({'error': 'No data provided'}), 400
    
    name = data.get('name')
    logging.info(f"Attempting to create trial company with name: {name}")
    
    if not name:
        logging.warning("Trial company creation attempted with empty name")
        return jsonify({'error': 'Company name is required'}), 400
    
    # Check if company name already exists
    existing_company = Company.query.filter_by(name=name).first()
    if existing_company:
        logging.warning(f"Trial company creation attempted with existing name: {name}")
        return jsonify({'error': 'Company name already exists'}), 400
    
    try:
        # Generate company ID
        company_id = uuid.uuid4().hex[:8].upper()
        logging.info(f"Generated trial company ID: {company_id}")
        
        # Create new trial company with default settings
        new_company = Company(id=company_id, name=name, worker_limit=5)
        
        # Set up 30-day trial
        new_company.set_trial_period(30)
        
        db.session.add(new_company)
        db.session.commit()
        
        logging.info(f"Trial company created successfully: {company_id} - {name} (expires: {new_company.expires_at})")
        return jsonify({
            'id': company_id,
            'name': name,
            'worker_limit': new_company.worker_limit,
            'is_trial': new_company.is_trial,
            'expires_at': new_company.expires_at.isoformat() if new_company.expires_at else None,
            'days_remaining': new_company.days_until_expiry,
            'message': 'Trial company created successfully! You have 30 days to try our service.'
        }), 201
    except Exception as e:
        db.session.rollback()
        stack_trace = traceback.format_exc()
        logging.error(f"Error creating trial company: {str(e)}\n{stack_trace}")
        return jsonify({'error': f'Failed to create trial company: {str(e)}'}), 500

@company_bp.route('/<company_id>', methods=['DELETE'])
@token_required
def delete_company(current_user, company_id):
    """Delete a company and all its related data - superadmin only."""
    logging.info(f"DELETE /companies/{company_id} endpoint called by {current_user.email}")
    
    # Check if user is superadmin
    if current_user.role != 'superadmin':
        logging.warning(f"Non-superadmin user ({current_user.email}) attempted to delete company")
        return jsonify({'error': 'Superadmin access required'}), 403
    
    try:
        # Find the company
        company = Company.query.get(company_id)
        if not company:
            return jsonify({'error': 'Company not found'}), 404
        
        company_name = company.name
        logging.info(f"Starting deletion of company: {company_name} (ID: {company_id})")
        
        # Start transaction
        try:
            # Get all users in this company for logging
            users = User.query.filter_by(company_id=company_id).all()
            user_count = len(users)
            
            # Delete all work times for users in this company
            work_times_deleted = WorkTime.query.filter_by(company_id=company_id).delete()
            logging.info(f"Deleted {work_times_deleted} work time records")
            
            # Delete all work schedules for users in this company
            work_schedules_deleted = 0
            for user in users:
                schedules_for_user = WorkSchedule.query.filter_by(user_id=user.id).delete()
                work_schedules_deleted += schedules_for_user
            logging.info(f"Deleted {work_schedules_deleted} work schedule records")
            
            # Get all years for this company to delete related holidays
            years = Year.query.filter_by(company_id=company_id).all()
            
            # Delete all holidays for years in this company
            holidays_deleted = 0
            for year in years:
                holidays_for_year = Holiday.query.filter_by(year_id=year.id).delete()
                holidays_deleted += holidays_for_year
            logging.info(f"Deleted {holidays_deleted} holiday records")
            
            # Delete all time ranges for holiday types in this company
            time_ranges_deleted = 0
            holiday_types = HolidayType.query.filter_by(company_id=company_id).all()
            for holiday_type in holiday_types:
                ranges_for_type = TimeRange.query.filter_by(holiday_type_id=holiday_type.id).delete()
                time_ranges_deleted += ranges_for_type
            logging.info(f"Deleted {time_ranges_deleted} time range records")
            
            # Delete all holiday types for this company
            holiday_types_deleted = HolidayType.query.filter_by(company_id=company_id).delete()
            logging.info(f"Deleted {holiday_types_deleted} holiday type records")
            
            # Delete all years for this company
            years_deleted = Year.query.filter_by(company_id=company_id).delete()
            logging.info(f"Deleted {years_deleted} year records")
            
            # Delete all users in this company
            users_deleted = User.query.filter_by(company_id=company_id).delete()
            logging.info(f"Deleted {users_deleted} user records")
            
            # Finally delete the company itself
            db.session.delete(company)
            
            # Commit all deletions
            db.session.commit()
            
            logging.info(f"Successfully deleted company {company_name} and all related data:")
            logging.info(f"  - {users_deleted} users")
            logging.info(f"  - {work_times_deleted} work time records")
            logging.info(f"  - {work_schedules_deleted} work schedule records")
            logging.info(f"  - {years_deleted} years")
            logging.info(f"  - {holidays_deleted} holidays")
            logging.info(f"  - {holiday_types_deleted} holiday types")
            logging.info(f"  - {time_ranges_deleted} time ranges")
            
            return jsonify({
                'message': f'Company "{company_name}" and all related data deleted successfully',
                'deleted_counts': {
                    'users': users_deleted,
                    'work_times': work_times_deleted,
                    'work_schedules': work_schedules_deleted,
                    'years': years_deleted,
                    'holidays': holidays_deleted,
                    'holiday_types': holiday_types_deleted,
                    'time_ranges': time_ranges_deleted
                }
            }), 200
            
        except Exception as e:
            db.session.rollback()
            raise e
            
    except Exception as e:
        db.session.rollback()
        stack_trace = traceback.format_exc()
        logging.error(f"Error deleting company {company_id}: {str(e)}\n{stack_trace}")
        return jsonify({'error': f'Failed to delete company: {str(e)}'}), 500
