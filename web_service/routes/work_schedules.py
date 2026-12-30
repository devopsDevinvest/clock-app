from flask import request, jsonify
from extensions import db, logging
from models import WorkSchedule, WorkTime, User
from . import work_schedules_bp
from utils.auth_helpers import token_required, can_access_user
from utils.vacation_helpers import update_remaining_vacation_days

@work_schedules_bp.route('', methods=['GET'])
@token_required
def get_work_schedules(current_user):
    user_id = request.args.get('user_id', type=int)
    import datetime
    year = request.args.get('year', type=int, default=datetime.datetime.now().year)

    if user_id:
        # Colleagues may view each other's schedules, but only within the company
        user = User.query.get(user_id)
        if not user:
            return jsonify({'error': 'User not found'}), 404
        if current_user.role != 'superadmin' and user.company_id != current_user.company_id:
            return jsonify({'error': 'Access denied'}), 403

        # Filter schedules by user_id and year
        schedules = WorkSchedule.query.filter_by(user_id=user_id)\
            .filter(WorkSchedule.date.like(f'{year}%'))\
            .all()
    else:
        # Default to fetching the current user's own schedule, filtered by year
        schedules = WorkSchedule.query.filter_by(user_id=current_user.id)\
            .filter(WorkSchedule.date.like(f'{year}%'))\
            .all()
        
    return jsonify([{
        'date': s.date,
        'startTime': s.start_time,
        'endTime': s.end_time,
        'type': s.type
    } for s in schedules])

@work_schedules_bp.route('/<int:user_id>/<string:date>', methods=['PUT'])
@token_required
def update_work_schedule(current_user, user_id, date):
    user = User.query.get(user_id)
    if not user:
        return jsonify({'error': 'User not found'}), 404
    if not can_access_user(current_user, user):
        return jsonify({'error': 'Access denied'}), 403

    data = request.get_json()
    schedule = WorkSchedule.query.filter_by(user_id=user_id, date=date).first()

    if schedule:
        schedule.start_time = data.get('startTime')
        schedule.end_time = data.get('endTime')
        schedule.type = data.get('type', 'regular')
    else:
        schedule = WorkSchedule(
            date=date,
            start_time=data.get('startTime'),
            end_time=data.get('endTime'),
            user_id=user_id,
            type=data.get('type', 'regular')
        )
        db.session.add(schedule)

    db.session.commit()

    # Update remaining vacation days and add to work time only if type is vacation
    if data.get('type') == 'vacation':
        update_remaining_vacation_days(user_id, date[:4])
        add_vacation_to_work_time(user_id, date)

    return jsonify({'message': 'Schedule updated successfully'})

@work_schedules_bp.route('/<int:user_id>/<string:date>', methods=['DELETE'])
@token_required
def delete_work_schedule(current_user, user_id, date):
    user = User.query.get(user_id)
    if not user:
        return jsonify({'error': 'User not found'}), 404
    if not can_access_user(current_user, user):
        return jsonify({'error': 'Access denied'}), 403

    schedule = WorkSchedule.query.filter_by(user_id=user_id, date=date).first()
    if schedule:
        # Only delete from WorkTime if type is vacation
        was_vacation = schedule.type == 'vacation'
        if was_vacation:
            # Delete corresponding vacation work time from WorkTime table
            vacation_work_time = WorkTime.query.filter_by(
                user_id=user_id,
                clock_in=f'{date} 00:00',
                clock_out=f'{date} 00:00',
                type_of_worktime='vacation'
            ).first()
            if vacation_work_time:
                db.session.delete(vacation_work_time)
        
        db.session.delete(schedule)
        db.session.commit()

        # Update remaining vacation days if type was vacation
        if was_vacation:
            update_remaining_vacation_days(user_id, date[:4])

        return jsonify({'message': 'Schedule deleted successfully'})
    return jsonify({'error': 'Schedule not found'}), 404

def add_vacation_to_work_time(user_id, date):
    # Add a vacation entry to the WorkTime table
    user = User.query.get(user_id)
    vacation_work_time = WorkTime(
        clock_in=f'{date} 00:00',
        clock_out=f'{date} 00:00',
        user_id=user_id,
        company_id=user.company_id,
        type_of_worktime='vacation'
    )
    db.session.add(vacation_work_time)
    db.session.commit()

    # Check if a vacation entry already exists in the WorkSchedule table
    existing_vacation_schedule = WorkSchedule.query.filter_by(
        user_id=user_id,
        date=date,
        type='vacation'
    ).first()

    if not existing_vacation_schedule:
        # Add a vacation entry to the WorkSchedule table
        vacation_schedule = WorkSchedule(
            date=date,
            start_time='00:00',
            end_time='00:00',
            user_id=user_id,
            type='vacation'
        )
        db.session.add(vacation_schedule)
        db.session.commit()
