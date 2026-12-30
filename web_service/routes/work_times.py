from flask import request, jsonify, send_file
from extensions import db, logging
from models import WorkTime
from . import work_times_bp
from utils.auth_helpers import token_required
from utils.pay_calculators import determine_pay_type, calculate_monthly_summary, calculate_date_range_summary

@work_times_bp.route('', methods=['GET'])
@token_required
def get_work_times(current_user):
    user_id = request.args.get('user_id', type=int)
    if user_id:
        if current_user.role != 'admin' and user_id != current_user.id:
            return jsonify({'error': 'Access denied'}), 403
        target_user_id = user_id
    else:
        target_user_id = current_user.id

    # Get regular work times from WorkTime table
    work_times = WorkTime.query.filter_by(
        user_id=target_user_id, 
        company_id=current_user.company_id
    ).all()

    # Convert and return all work times
    all_work_times = [work_time.to_dict() for work_time in work_times]
    return jsonify(all_work_times)

@work_times_bp.route('', methods=['POST'])
@token_required
def add_work_time(current_user):
    data = request.get_json()
    logging.info(f"Adding work time: {data}")
    
    try:
        # Determine pay type based on clock-in datetime and company
        pay_type = determine_pay_type(data['clockIn'], current_user.company_id)
        
        new_work_time = WorkTime(
            clock_in=data['clockIn'],
            clock_out=data['clockOut'],
            user_id=current_user.id,
            company_id=current_user.company_id,
            type_of_worktime=data.get('typeOfWorktime', 'regular'),
            pay_type=pay_type['code']  # Use the code part of the pay_type
        )
        db.session.add(new_work_time)
        db.session.commit()
        return jsonify(new_work_time.to_dict()), 201
    except Exception as e:
        logging.error(f"Error adding work time: {e}")
        return jsonify({'error': f'Failed to add work time: {str(e)}'}), 500

@work_times_bp.route('/<int:id>', methods=['PUT'])
@token_required
def update_work_time(current_user, id):
    data = request.get_json()
    logging.info(f"Updating work time with id: {id} with data: {data}")
    work_time = WorkTime.query.get(id)
    if (work_time is None or work_time.user_id != current_user.id or 
        work_time.company_id != current_user.company_id):
        logging.warning(f"Work time not found or user/company mismatch for id: {id}")
        return jsonify({'error': 'Work time not found'}), 404
    if work_time.type_of_worktime == 'vacation':
        logging.warning(f"Attempt to update vacation work time with id: {id}")
        return jsonify({'error': 'Cannot update vacation work time'}), 403
    
    work_time.clock_in = data['clockIn']
    work_time.clock_out = data['clockOut']
    work_time.type_of_worktime = data.get('typeOfWorktime', work_time.type_of_worktime)
    
    try:
        # Update pay type based on the new clock-in date and company
        pay_type = determine_pay_type(data['clockIn'], current_user.company_id)
        
        work_time.pay_type = pay_type['code']  # Use the code part
        
        db.session.commit()
        logging.info(f"Work time with id: {id} updated successfully")
        return jsonify(work_time.to_dict()), 200
    except Exception as e:
        db.session.rollback()
        logging.error(f"Error updating work time: {e}")
        return jsonify({'error': f'Failed to update work time: {str(e)}'}), 500

@work_times_bp.route('/<int:id>', methods=['DELETE'])
@token_required
def delete_work_time(current_user, id):
    logging.info(f"Deleting work time with id: {id}")
    work_time = WorkTime.query.get(id)
    if (work_time is None or work_time.user_id != current_user.id or 
        work_time.company_id != current_user.company_id):
        logging.warning(f"Work time not found or user/company mismatch for id: {id}")
        return jsonify({'error': 'Work time not found'}), 404
    if work_time.type_of_worktime == 'vacation':
        logging.warning(f"Attempt to delete vacation work time with id: {id}")
        return jsonify({'error': 'Cannot delete vacation work time'}), 403
    db.session.delete(work_time)
    db.session.commit()
    logging.info(f"Work time with id: {id} deleted successfully")
    return jsonify({'message': 'Work time deleted'}), 200

@work_times_bp.route('/summary', methods=['GET'])
@token_required
def get_monthly_summary(current_user):
    """
    Endpoint to get the monthly summary for a user.
    """
    try:
        year = request.args.get('year', type=int)
        month = request.args.get('month', type=int)
        user_id = request.args.get('user_id', type=int)

        if not year or not month:
            return jsonify({'error': 'Year and month are required'}), 400
            
        # Use the provided user_id if the current user is an admin, otherwise use current user's id
        target_user_id = user_id if user_id and current_user.role == 'admin' else current_user.id

        summary = calculate_monthly_summary(
            user_id=target_user_id,
            company_id=current_user.company_id,
            year=year,
            month=month
        )

        return jsonify(summary), 200
    except Exception as e:
        logging.error(f"Error fetching monthly summary: {e}")
        return jsonify({'error': 'Failed to fetch monthly summary'}), 500

@work_times_bp.route('/vacation_days', methods=['GET'])
@token_required
def get_vacation_days_for_month(current_user):
    try:
        user_id = request.args.get('user_id', current_user.id, type=int)
        if current_user.role != 'admin' and user_id != current_user.id:
            return jsonify({'error': 'Access denied'}), 403

        year = request.args.get('year')
        month = request.args.get('month')
        
        if not year or not month:
            return jsonify({'error': 'Year and month are required'}), 400

        # Base query for user's vacation days from WorkTime table
        import datetime
        
        query = WorkTime.query.filter_by(
            user_id=user_id,
            company_id=current_user.company_id,
            type_of_worktime='vacation'
        )
        
        # Add year and month filters
        try:
            month_num = datetime.datetime.strptime(month, '%B').month
            query = query.filter(WorkTime.clock_in.like(f'{year}-{month_num:02d}-%'))
        except ValueError:
            return jsonify({'error': 'Invalid month format'}), 400
        
        # Count the vacation days
        vacation_days = query.count()
        
        return jsonify({'vacation_days': vacation_days})
    except Exception as e:
        logging.error(f'Error calculating vacation days: {e}')
        return jsonify({'error': 'Failed to calculate vacation days'}), 500

@work_times_bp.route('/update_time', methods=['PUT'])
@token_required
def update_work_time_time(current_user):
    data = request.get_json()
    work_time_id = data.get('workTimeId')
    new_clock_in_time = data.get('newClockInTime')
    new_clock_out_time = data.get('newClockOutTime')

    if not work_time_id or not new_clock_in_time or not new_clock_out_time:
        return jsonify({'error': 'Missing required parameters'}), 400

    work_time = WorkTime.query.get(work_time_id)
    if not work_time or work_time.user_id != current_user.id:
        return jsonify({'error': 'Work time not found or access denied'}), 404

    try:
        import datetime
        original_date = datetime.datetime.strptime(work_time.clock_in, '%Y-%m-%d %H:%M').strftime('%Y-%m-%d')
        work_time.clock_in = f"{original_date} {new_clock_in_time.split(' ')[1]}"
        work_time.clock_out = f"{original_date} {new_clock_out_time.split(' ')[1]}"
        db.session.commit()
        return jsonify({'message': 'Work time updated successfully'}), 200
    except Exception as e:
        db.session.rollback()
        return jsonify({'error': str(e)}), 500

@work_times_bp.route('/by_date_range', methods=['GET'])
@token_required
def get_work_times_by_date_range(current_user):
    """
    Endpoint to get work times for a specific user within a date range.
    """
    try:
        user_id = request.args.get('user_id', type=int)
        start_date = request.args.get('start_date')
        end_date = request.args.get('end_date')
        
        if not user_id or not start_date or not end_date:
            return jsonify({'error': 'User ID, start date, and end date are required'}), 400
            
        # Check permissions
        if current_user.role != 'admin' and user_id != current_user.id:
            return jsonify({'error': 'Access denied'}), 403
            
        # Query work times within date range
        work_times = WorkTime.query.filter(
            WorkTime.user_id == user_id,
            WorkTime.company_id == current_user.company_id,
            WorkTime.clock_in >= start_date,
            WorkTime.clock_in <= end_date + ' 23:59:59'  # Include the entire end date
        ).order_by(WorkTime.clock_in).all()
        
        # Convert to dict for JSON response
        work_times_data = [work_time.to_dict() for work_time in work_times]
        
        return jsonify(work_times_data), 200
    except Exception as e:
        logging.error(f"Error fetching work times by date range: {e}")
        return jsonify({'error': 'Failed to fetch work times data'}), 500

@work_times_bp.route('/pdf_summary', methods=['GET'])
@token_required
def get_pdf_summary(current_user):
    """
    Endpoint to get a summary of work times for a specific date range,
    formatted for PDF generation.
    """
    try:
        user_id = request.args.get('user_id', type=int)
        start_date = request.args.get('start_date')
        end_date = request.args.get('end_date')
        
        if not user_id or not start_date or not end_date:
            return jsonify({'error': 'User ID, start date, and end date are required'}), 400
            
        # Check permissions
        if current_user.role != 'admin' and user_id != current_user.id:
            return jsonify({'error': 'Access denied'}), 403
        
        # Get the summary data
        summary = calculate_date_range_summary(
            user_id=user_id,
            company_id=current_user.company_id,
            start_date=start_date,
            end_date=end_date
        )
        
        # Get detailed work time entries for the period
        work_times = WorkTime.query.filter(
            WorkTime.user_id == user_id,
            WorkTime.company_id == current_user.company_id,
            WorkTime.clock_in >= start_date + ' 00:00:00',
            WorkTime.clock_in <= end_date + ' 23:59:59'
        ).order_by(WorkTime.clock_in).all()
        
        # Convert work times to dict
        work_times_data = [work_time.to_dict() for work_time in work_times]
        
        # Add the work times to the response
        summary['work_times'] = work_times_data

        # Count unique vacation days
        vacation_dates = set()
        for wt in work_times:
            if wt.type_of_worktime == 'vacation':
                # Extract date part from clock_in (assume format 'YYYY-MM-DD HH:MM')
                date_str = str(wt.clock_in)[:10]
                vacation_dates.add(date_str)
        summary['vacation_days_count'] = len(vacation_dates)
        
        # Get user details
        from models import User
        user = User.query.filter_by(id=user_id, company_id=current_user.company_id).first()
        if user:
            summary['user'] = {
                'id': user.id,
                'name': f"{user.first_name} {user.last_name}",
                'email': user.email
            }
        
        return jsonify(summary), 200
    except Exception as e:
        logging.error(f"Error generating PDF summary: {e}")
        return jsonify({'error': f'Failed to generate PDF summary: {str(e)}'}), 500

