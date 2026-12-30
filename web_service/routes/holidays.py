from flask import request, jsonify
from extensions import db, logging
from models import Year, Holiday, HolidayType, TimeRange
from . import holidays_bp
from utils.auth_helpers import token_required
import datetime
import traceback

@holidays_bp.route('', methods=['POST'])
@token_required
def create_year(current_user):
    """Create a new year with holiday configurations."""
    if (current_user.role != 'admin'):
        return jsonify({'error': 'Admin access required'}), 403
        
    data = request.get_json()
    year_value = data.get('year')
    vacation_days = data.get('vacationDaysPerEmployee', 25)
    holidays_data = data.get('publicHolidays', [])
    ob_type_configs = data.get('obTypeConfigs', [])
    
    # Validate year
    if not year_value:
        return jsonify({'error': 'Year is required'}), 400
    
    # Check if year already exists for this company
    existing_year = Year.query.filter_by(year=year_value, company_id=current_user.company_id).first()
    if existing_year:
        return jsonify({'error': f'Year {year_value} already exists for your company'}), 409
    
    try:
        # Create new year record
        new_year = Year(
            year=year_value,
            company_id=current_user.company_id,
            vacation_days_per_employee=vacation_days,
            description=data.get('description', f'Year {year_value} configuration')
        )
        db.session.add(new_year)
        db.session.flush()  # Get the year ID without committing
        
        # Initialize holiday_types dictionary here, before any conditional logic
        holiday_types = {}
        
        # Process OB type configurations - create year-specific configs
        if ob_type_configs:
            logging.info(f"Processing {len(ob_type_configs)} OB type configs for year {year_value}")
            for config in ob_type_configs:
                code = config.get('code')
                if not code:
                    continue
                
                # Create new holiday type for this specific year and company
                new_holiday_type = HolidayType(
                    code=code,
                    description=config.get('description', f'Holiday type {code}'),
                    base_multiplier=config.get('baseMultiplier', 1.0),
                    company_id=current_user.company_id,
                    year_id=new_year.id
                )
                db.session.add(new_holiday_type)
                db.session.flush()
                
                # Process time ranges if defined
                time_ranges = config.get('timeRanges', [])
                for tr in time_ranges:
                    new_time_range = TimeRange(
                        holiday_type_id=new_holiday_type.id,
                        start_time=tr.get('startTime'),
                        end_time=tr.get('endTime'),
                        multiplier=tr.get('multiplier', new_holiday_type.base_multiplier),
                        description=tr.get('description', '')
                    )
                    db.session.add(new_time_range)
                
                holiday_types[code] = new_holiday_type
        else:
            # Create default OB types for this year with default time ranges
            default_configs = [
                {
                    "code": "OB1", 
                    "description": "Standard rate with special rate after set time",
                    "base_multiplier": 1.0,
                    "time_ranges": [
                        {"start_time": "20:00", "end_time": "23:59", "multiplier": 1.7}
                    ]
                },
                {
                    "code": "OB2", 
                    "description": "Standard rate with special rate after set time",
                    "base_multiplier": 1.0,
                    "time_ranges": [
                        {"start_time": "12:00", "end_time": "23:59", "multiplier": 2.0}
                    ]
                },
                {
                    "code": "OB3", 
                    "description": "Fixed multiplier all day",
                    "base_multiplier": 2.0,
                    "time_ranges": []
                }
            ]
            
            for config in default_configs:
                # Create new holiday type for each default config
                new_holiday_type = HolidayType(
                    code=config["code"],
                    description=config["description"],
                    base_multiplier=config["base_multiplier"],
                    company_id=current_user.company_id,
                    year_id=new_year.id
                )
                db.session.add(new_holiday_type)
                db.session.flush()
                
                # Add time ranges
                for tr in config.get("time_ranges", []):
                    new_time_range = TimeRange(
                        holiday_type_id=new_holiday_type.id,
                        start_time=tr["start_time"],
                        end_time=tr["end_time"],
                        multiplier=tr["multiplier"],
                        description=""
                    )
                    db.session.add(new_time_range)
                
                holiday_types[config["code"]] = new_holiday_type
        
        # Add specified holidays
        added_dates = set()
        for holiday in holidays_data:
            date_str = holiday.get('date')
            type_code = holiday.get('type', 'OB1')
            
            if not date_str:
                continue
                
            # Parse date in format YYYY-MM-DD
            try:
                holiday_date = datetime.datetime.strptime(date_str, '%Y-%m-%d').date()
            except ValueError:
                logging.warning(f"Invalid date format: {date_str}, expected YYYY-MM-DD")
                continue
                
            added_dates.add(holiday_date)
            
            if type_code not in holiday_types:
                logging.warning(f"Holiday type {type_code} not found, defaulting to OB1")
                type_code = 'OB1'  # Default to OB1 if type doesn't exist
                
            holiday_entry = Holiday(
                year_id=new_year.id,
                date=holiday_date,
                holiday_type_id=holiday_types[type_code].id,
                name=holiday.get('name', f'Holiday on {date_str}')
            )
            db.session.add(holiday_entry)
        
        # Add weekend defaults for the entire year (Saturdays=OB2, Sundays=OB3)
        # but only for dates not explicitly added above
        start_date = datetime.date(year_value, 1, 1)
        end_date = datetime.date(year_value, 12, 31)
        current_date = start_date
        
        while current_date <= end_date:
            # Skip dates already added explicitly
            if current_date in added_dates:
                current_date += datetime.timedelta(days=1)
                continue
                
            # Add weekend defaults
            if current_date.weekday() == 5:  # Saturday (5)
                weekend_holiday = Holiday(
                    year_id=new_year.id,
                    date=current_date,
                    holiday_type_id=holiday_types['OB2'].id,
                    name=f"Saturday {current_date}"
                )
                db.session.add(weekend_holiday)
            elif current_date.weekday() == 6:  # Sunday (6)
                weekend_holiday = Holiday(
                    year_id=new_year.id,
                    date=current_date,
                    holiday_type_id=holiday_types['OB3'].id,
                    name=f"Sunday {current_date}"
                )
                db.session.add(weekend_holiday)
                
            current_date += datetime.timedelta(days=1)
            
        db.session.commit()
        return jsonify({'message': f'Year {year_value} created successfully', 'id': new_year.id}), 201
        
    except Exception as e:
        db.session.rollback()
        logging.error(f"Error creating year: {e}")
        traceback.print_exc()
        return jsonify({'error': f'Failed to create year: {str(e)}'}), 500

@holidays_bp.route('', methods=['GET'])
@token_required
def get_years(current_user):
    """Get all available years for the current company."""
    try:
        years = Year.query.filter_by(company_id=current_user.company_id).order_by(Year.year.desc()).all()
        return jsonify([{
            'id': year.id,
            'year': year.year,
            'vacation_days_per_employee': year.vacation_days_per_employee
        } for year in years]), 200
    except Exception as e:
        logging.error(f"Error getting years: {e}")
        return jsonify({'error': f'Failed to get years: {str(e)}'}), 500

@holidays_bp.route('/<int:year_id>', methods=['GET'])
@token_required
def get_year(current_user, year_id):
    """Get year details with holidays."""
    try:
        year = Year.query.get(year_id)
        if not year:
            return jsonify({'error': 'Year not found'}), 404
            
        # Check company access
        if year.company_id != current_user.company_id:
            return jsonify({'error': 'Access denied to this year'}), 403
            
        # Get holidays for this year with their types
        holidays = db.session.query(
            Holiday, HolidayType
        ).join(
            HolidayType, Holiday.holiday_type_id == HolidayType.id
        ).filter(
            Holiday.year_id == year_id
        ).all()
        
        # Format holidays data
        holidays_data = [{
            'date': h.Holiday.date.isoformat(),
            'type_code': h.HolidayType.code
        } for h in holidays]
        
        # Get OB type configurations for this specific year
        ob_type_configs = HolidayType.query.filter_by(
            company_id=current_user.company_id,
            year_id=year_id
        ).all()
        
        # Format OB type configurations with time ranges
        ob_configs_data = []
        for ht in ob_type_configs:
            # Get time ranges for this holiday type
            time_ranges = TimeRange.query.filter_by(holiday_type_id=ht.id).all()
            time_range_data = [{
                'startTime': tr.start_time,
                'endTime': tr.end_time,
                'multiplier': tr.multiplier,
                'description': tr.description
            } for tr in time_ranges]
            
            ob_configs_data.append({
                'code': ht.code,
                'description': ht.description,
                'baseMultiplier': ht.base_multiplier,
                'timeRanges': time_range_data
            })
        
        return jsonify({
            'id': year.id,
            'year': year.year,
            'vacation_days_per_employee': year.vacation_days_per_employee,
            'holidays': holidays_data,
            'ob_type_configs': ob_configs_data  # Add OB type configurations
        }), 200
    except Exception as e:
        logging.error(f"Error getting year details: {e}")
        return jsonify({'error': f'Failed to get year details: {str(e)}'}), 500

@holidays_bp.route('/<int:year_id>', methods=['PUT'])
@token_required
def update_year(current_user, year_id):
    """Update an existing year with new configuration."""
    if current_user.role != 'admin':
        return jsonify({'error': 'Admin access required'}), 403
        
    # Check if year exists
    year = Year.query.get(year_id)
    if not year:
        return jsonify({'error': f'Year with ID {year_id} not found'}), 404
        
    # Check company access
    if year.company_id != current_user.company_id:
        return jsonify({'error': 'Access denied to this year'}), 403
        
    data = request.get_json()
    
    try:
        # Update basic year information
        if 'vacationDaysPerEmployee' in data:
            year.vacation_days_per_employee = data['vacationDaysPerEmployee']
            
        if 'description' in data:
            year.description = data['description']
            
        # Process OB type configurations
        if 'obTypeConfigs' in data:
            ob_type_configs = data['obTypeConfigs']
            logging.info(f"Processing {len(ob_type_configs)} OB type configs for year {year.year}")
            
            # Get existing OB types for THIS SPECIFIC YEAR - this is key for non-unique codes
            existing_ob_types = HolidayType.query.filter_by(
                company_id=current_user.company_id,
                year_id=year_id
            ).all()
            
            # Map existing OB types by code for easier lookup, but only for this specific year
            existing_ob_by_code = {ht.code: ht for ht in existing_ob_types}
            
            # Process each OB type config
            # In the update_year function, inside the 'obTypeConfigs' processing section

            for config in ob_type_configs:
                code = config.get('code')
                if not code:
                    continue
                    
                # Check if this OB type already exists for this year
                if code in existing_ob_by_code:
                    # Update existing OB type config
                    ob_type = existing_ob_by_code[code]
                    
                    # Update the properties with values from request
                    ob_type.description = config.get('description', ob_type.description)
                    ob_type.base_multiplier = config.get('baseMultiplier', ob_type.base_multiplier)
                    
                    # Handle time ranges - first delete existing ones
                    TimeRange.query.filter_by(holiday_type_id=ob_type.id).delete()
                    
                    # Then add new time ranges
                    time_ranges = config.get('timeRanges', [])
                    for tr in time_ranges:
                        new_time_range = TimeRange(
                            holiday_type_id=ob_type.id,
                            start_time=tr.get('startTime'),
                            end_time=tr.get('endTime'),
                            multiplier=tr.get('multiplier', ob_type.base_multiplier),
                            description=tr.get('description', '')
                        )
                        db.session.add(new_time_range)
                    
                    # Log the update
                    logging.info(f"Updated OB type {code} with baseMultiplier={ob_type.base_multiplier}")
                else:
                    # Create new OB type (your existing code for creating new ones)
                    new_ob_type = HolidayType(
                        code=code,
                        description=config.get('description', f'Holiday type {code}'),
                        base_multiplier=config.get('baseMultiplier', 1.0),
                        company_id=current_user.company_id,
                        year_id=year_id
                    )
                    db.session.add(new_ob_type)
                    db.session.flush()  # Flush to get ID assigned
                    
                    # Add time ranges
                    time_ranges = config.get('timeRanges', [])
                    for tr in time_ranges:
                        new_time_range = TimeRange(
                            holiday_type_id=new_ob_type.id,
                            start_time=tr.get('startTime'),
                            end_time=tr.get('endTime'),
                            multiplier=tr.get('multiplier', new_ob_type.base_multiplier),
                            description=tr.get('description', '')
                        )
                        db.session.add(new_time_range)
                    
                    # Update the lookup dictionary with the new holiday type
                    existing_ob_by_code[code] = new_ob_type
        
        # Keep track of dates that should not be deleted (keeps weekends)
        holidays_to_keep = set()
        
        # Process submitted holidays - keep track of manually specified weekends
        manually_specified_weekends = set()
        
        if 'publicHolidays' in data:
            holidays_data = data['publicHolidays']
            
            # Use our updated holiday types dictionary that includes both existing and newly created types
            holiday_types = existing_ob_by_code
            
            # Process each submitted holiday
            for holiday in holidays_data:
                date_str = holiday.get('date')
                type_code = holiday.get('type', 'OB1')
                
                if not date_str:
                    continue
                    
                holiday_date = datetime.datetime.strptime(date_str, '%Y-%m-%d').date()
                holidays_to_keep.add(holiday_date)
                
                # Check if it's a weekend
                is_weekend = holiday_date.weekday() >= 5
                if is_weekend:
                    manually_specified_weekends.add(holiday_date)
                
                # Make sure we have the holiday type for this code
                if type_code not in holiday_types:
                    logging.warning(f"Holiday type code '{type_code}' not found, defaulting to OB1")
                    # If OB1 doesn't exist either, create it
                    if 'OB1' not in holiday_types:
                        new_type = HolidayType(
                            code='OB1',
                            description='Standard rate with special rate after set time',
                            base_multiplier=1.0,
                            special_rate_start_time='20:00',
                            special_rate_multiplier=1.7,
                            company_id=current_user.company_id,
                            year_id=year_id
                        )
                        db.session.add(new_type)
                        db.session.flush()
                        holiday_types['OB1'] = new_type
                    type_code = 'OB1'
                
                # Check if this holiday already exists
                existing_holiday = Holiday.query.filter_by(
                    year_id=year.id,
                    date=holiday_date
                ).first()
                
                if existing_holiday:
                    # Update existing holiday type
                    existing_holiday.holiday_type_id = holiday_types[type_code].id
                    existing_holiday.name = holiday.get('name', f'Holiday on {date_str}')
                else:
                    # Add new holiday
                    new_holiday = Holiday(
                        year_id=year.id,
                        date=holiday_date,
                        holiday_type_id=holiday_types[type_code].id,
                        name=holiday.get('name', f'Holiday on {date_str}')
                    )
                    db.session.add(new_holiday)
        
        # Add this right before db.session.commit() in update_year function
        # Delete holidays that weren't in the submitted data
        all_holidays = Holiday.query.filter_by(year_id=year.id).all()
        for holiday in all_holidays:
            holiday_date = holiday.date
            
            # If not in holidays_to_keep, delete unless it's a non-specified weekend default
            if holiday_date not in holidays_to_keep:
                is_weekend = holiday_date.weekday() >= 5
                
                # Only delete weekends if they've been manually specified somewhere
                if not is_weekend or holiday_date in manually_specified_weekends:
                    db.session.delete(holiday)
                    logging.info(f"Deleting holiday: {holiday_date}")

        db.session.commit()
        
        # Now recalculate pay types for all work time entries in this year
        from utils.pay_calculators import recalculate_pay_types_for_year
        updated_entries = recalculate_pay_types_for_year(year.year, current_user.company_id)
        
        return jsonify({
            'message': f'Year {year.year} updated successfully. Updated pay types for {updated_entries} work time entries.',
            'id': year.id
        }), 200
        
    except Exception as e:
        db.session.rollback()
        logging.error(f"Error updating year: {e}")
        traceback.print_exc()
        return jsonify({'error': f'Failed to update year: {str(e)}'}), 500

@holidays_bp.route('/holiday_types', methods=['GET'])
@token_required
def get_holiday_types(current_user):
    """Get all holiday types."""
    try:
        types = HolidayType.query.filter_by(company_id=current_user.company_id).all()
        return jsonify([{
            'id': ht.id,
            'code': ht.code
        } for ht in types]), 200
    except Exception as e:
        logging.error(f"Error getting holiday types: {e}")
        return jsonify({'error': f'Failed to get holiday types: {str(e)}'}), 500
