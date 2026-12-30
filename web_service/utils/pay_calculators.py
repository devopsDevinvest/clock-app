import datetime
from extensions import logging
from models import Year, Holiday, HolidayType, WorkTime

def determine_pay_type(datetime_str, company_id):
    """
    Determine the pay type and multiplier for a specific datetime.
    
    Args:
        datetime_str: DateTime string in format 'YYYY-MM-DD HH:MM'
        company_id: Company ID to filter years and holiday types
        
    Returns:
        dict: Holiday type code and applicable multiplier
    """
    try:
        # Parse the datetime string
        date_obj = datetime.datetime.strptime(datetime_str, '%Y-%m-%d %H:%M')
        date_str = date_obj.strftime('%Y-%m-%d')
        time_obj = date_obj.time()
        time_str = date_obj.strftime('%H:%M')
        
        # Get the Year record for this date's year and company
        year_value = date_obj.year
        year_record = Year.query.filter_by(year=year_value, company_id=company_id).first()
        
        if not year_record:
            # Get default OB1 for this company
            default_ob = HolidayType.query.filter_by(code='OB1', company_id=company_id).first()
            if default_ob:
                return {'code': default_ob.code, 'multiplier': default_ob.base_multiplier}
            # Fall back to generic default
            return {'code': 'OB1', 'multiplier': 1.0}
        
        # Find the holiday entry for this date
        holiday = Holiday.query.filter(
            Holiday.year_id == year_record.id,
            Holiday.date == date_obj.date()
        ).first()
        
        if not holiday:
            # Get default OB1 for this company
            default_ob = HolidayType.query.filter_by(code='OB1', company_id=company_id, year_id=year_record.id).first()
            if default_ob:
                return {'code': default_ob.code, 'multiplier': default_ob.base_multiplier}
            return {'code': 'OB1', 'multiplier': 1.0}
        
        # Get the holiday type with payment rules
        holiday_type = HolidayType.query.get(holiday.holiday_type_id)
        
        if not holiday_type:
            # Get default OB1 for this company
            default_ob = HolidayType.query.filter_by(code='OB1', company_id=company_id, year_id=year_record.id).first()
            if default_ob:
                return {'code': default_ob.code, 'multiplier': default_ob.base_multiplier}
            return {'code': 'OB1', 'multiplier': 1.0}
        
        # Default to base multiplier
        multiplier = holiday_type.base_multiplier
        
        # Check if any time range applies based on current time
        from models import TimeRange
        time_ranges = TimeRange.query.filter_by(holiday_type_id=holiday_type.id).all()
        
        for time_range in time_ranges:
            # Check if current time falls within this range
            if time_range.start_time <= time_str <= time_range.end_time:
                multiplier = time_range.multiplier
                break
        
        return {
            'code': holiday_type.code,
            'multiplier': multiplier,
        }
        
    except Exception as e:
        logging.error(f"Error determining pay type: {e}")
        return {'code': 'OB1', 'multiplier': 1.0}
    
      # Default if any error occurs


def calculate_ob_time(work_time):
    """
    Calculate total time and OB time for a given work time based on its OB type.

    Args:
        work_time (WorkTime): The work time entry to process.

    Returns:
        dict: A dictionary containing total time and OB time in hours.
    """
    try:
        # Check if the work time is "regular"
        if work_time.type_of_worktime != 'regular':
            # If not "regular," OB types do not apply
            total_time = (datetime.datetime.strptime(work_time.clock_out, '%Y-%m-%d %H:%M') -
                          datetime.datetime.strptime(work_time.clock_in, '%Y-%m-%d %H:%M')).total_seconds() / 3600
            return {
                "total_time": total_time,
                "ob_time": 0.0
            }

        # Parse clock-in and clock-out times
        clock_in = datetime.datetime.strptime(work_time.clock_in, '%Y-%m-%d %H:%M')
        clock_out = datetime.datetime.strptime(work_time.clock_out, '%Y-%m-%d %H:%M')

        # Fetch the pay type and corresponding settings
        pay_type = work_time.pay_type.upper()
        # OB rules are defined per year, so use the rules of the year the shift belongs to
        holiday_type = HolidayType.query.join(Year, HolidayType.year_id == Year.id).filter(
            HolidayType.code == pay_type,
            HolidayType.company_id == work_time.company_id,
            Year.year == clock_in.year
        ).first()

        if not holiday_type:
            logging.warning(f"No holiday type configuration found for pay type: {pay_type}")
            return {
                "total_time": (clock_out - clock_in).total_seconds() / 3600,
                "ob_time": 0.0
            }

        # Get all time ranges for this holiday type
        from models import TimeRange
        time_ranges = TimeRange.query.filter_by(holiday_type_id=holiday_type.id).order_by(TimeRange.start_time).all()

        # Initialize total and OB time
        total_time = 0.0
        ob_time = 0.0
        
        # Handle different scenarios based on whether there are time ranges
        if not time_ranges:
            # No time ranges defined, use base multiplier for all time
            duration = (clock_out - clock_in).total_seconds() / 3600
            ob_time = duration
            total_time = duration * holiday_type.base_multiplier
        else:
            # Calculate work duration in segments according to time ranges
            current_time = clock_in
            while current_time < clock_out:
                # Get the current time as a string for comparison
                time_str = current_time.strftime('%H:%M')
                
                # Find the applicable time range or use base multiplier
                applicable_multiplier = holiday_type.base_multiplier
                applicable_end_time = None
                
                for time_range in time_ranges:
                    # If current time is in a time range, use that multiplier
                    if time_range.start_time <= time_str <= time_range.end_time:
                        applicable_multiplier = time_range.multiplier
                        range_end_time = datetime.datetime.strptime(time_range.end_time, '%H:%M').time()
                        applicable_end_time = datetime.datetime.combine(current_time.date(), range_end_time)
                        # Add 1 minute to move past the end of this range
                        applicable_end_time = applicable_end_time + datetime.timedelta(minutes=1)
                        break
                    # If current time is before a time range starts, calculate until that range starts
                    elif time_str < time_range.start_time:
                        range_start_time = datetime.datetime.strptime(time_range.start_time, '%H:%M').time()
                        applicable_end_time = datetime.datetime.combine(current_time.date(), range_start_time)
                        break
                
                # If no applicable end time was found, or end time is past clock_out
                if not applicable_end_time or applicable_end_time > clock_out:
                    applicable_end_time = clock_out
                
                # Calculate duration for this segment
                segment_duration = (applicable_end_time - current_time).total_seconds() / 3600
                
                # Add to totals
                if segment_duration > 0:
                    if applicable_multiplier > 1.0:
                        ob_time += segment_duration
                    total_time += segment_duration * applicable_multiplier
                
                # Move to next segment
                current_time = applicable_end_time

        return {
            "total_time": total_time,
            "ob_time": ob_time
        }
    except Exception as e:
        logging.error(f"Error calculating OB time: {e}")
        return {
            "total_time": 0.0,
            "ob_time": 0.0
        }
    

def calculate_monthly_summary(user_id, company_id, year, month):
    """
    Calculate the total time and OB times (OB1, OB2, OB3) for a given user in a specific month and year.

    Args:
        user_id (int): The ID of the user.
        company_id (str): The ID of the company.
        year (int): The year to filter work times.
        month (int): The month to filter work times.

    Returns:
        dict: A dictionary containing total time, OB1 time, OB2 time, and OB3 time in hours.
    """
    try:
        # Query all work times for the user in the specified month and year
        work_times = WorkTime.query.filter(
            WorkTime.user_id == user_id,
            WorkTime.company_id == company_id,
            WorkTime.clock_in.like(f"{year}-{month:02d}-%")
        ).all()

        # Initialize totals
        total_time = 0.0
        ob1_time = 0.0
        ob2_time = 0.0
        ob3_time = 0.0

        # Loop through each work time and calculate OB times
        for work_time in work_times:
            # Skip non-regular work times (vacation, sick leave, etc.)
            if work_time.type_of_worktime != 'regular':
                continue
                
            result = calculate_ob_time(work_time)
            total_time += result["total_time"]

            # Add OB times based on the pay type
            if work_time.pay_type.upper() == "OB1":
                ob1_time += result["ob_time"]
            elif work_time.pay_type.upper() == "OB2":
                ob2_time += result["ob_time"]
            elif work_time.pay_type.upper() == "OB3":
                ob3_time += result["ob_time"]

        return {
            "total_time": total_time,
            "ob1_time": ob1_time,
            "ob2_time": ob2_time,
            "ob3_time": ob3_time
        }
    except Exception as e:
        logging.error(f"Error calculating monthly summary: {e}")
        return {
            "total_time": 0.0,
            "ob1_time": 0.0,
            "ob2_time": 0.0,
            "ob3_time": 0.0
        }
  

def recalculate_pay_types_for_year(year_value, company_id, updated_data=None):
    """
    Recalculate pay types for all work entries in a specific year.
    """
    try:
        # Get the year record
        year = Year.query.filter_by(year=year_value, company_id=company_id).first()
        if not year:
            logging.error(f"Year {year_value} not found for company {company_id}")
            return 0
            
        # Find all work times in this year
        year_start = f"{year_value}-01-01"
        year_end = f"{year_value}-12-31 23:59"
        
        work_times = WorkTime.query.filter(
            WorkTime.company_id == company_id,
            WorkTime.clock_in >= year_start,
            WorkTime.clock_in <= year_end
        ).all()
        
        # Update each work time's pay type
        count = 0
        for work_time in work_times:
            # Skip non-regular work times
            if work_time.type_of_worktime != 'regular':
                continue
                
            # Determine the correct pay type
            pay_info = determine_pay_type(work_time.clock_in, company_id)
            
            # Only update if the pay type has changed
            if work_time.pay_type != pay_info['code']:
                work_time.pay_type = pay_info['code']
                count += 1
            
        # Commit all changes
        from extensions import db
        db.session.commit()
        
        logging.info(f"Recalculated {count} pay types for year {year_value}")
        return count
        
    except Exception as e:
        logging.error(f"Error recalculating pay types for year {year_value}: {e}")
        from extensions import db
        db.session.rollback()
        raise

def calculate_date_range_summary(user_id, company_id, start_date, end_date):
    """
    Calculate a summary of work times for a specified date range.
    Similar to calculate_monthly_summary but for a custom date range.
    
    Args:
        user_id: The ID of the user
        company_id: The ID of the company
        start_date: Start date in format 'YYYY-MM-DD'
        end_date: End date in format 'YYYY-MM-DD'
        
    Returns:
        Dictionary with summary information
    """
    from models import WorkTime
    import datetime
    
    # Add time to make sure we capture the full days
    start_datetime = f"{start_date} 00:00:00"
    end_datetime = f"{end_date} 23:59:59"
    
    # Query work times for the date range
    work_times = WorkTime.query.filter(
        WorkTime.user_id == user_id,
        WorkTime.company_id == company_id,
        WorkTime.clock_in >= start_datetime,
        WorkTime.clock_in <= end_datetime
    ).all()
    
    # Initialize counters
    total_time = 0.0  # Only for regular work hours (including OB time)
    ob1_time = 0.0
    ob2_time = 0.0
    ob3_time = 0.0
    regular_time = 0.0
    sick_time = 0.0
    vacation_time = 0.0
    vab_time = 0.0
    
    # Process each work time
    for work_time in work_times:
        # Calculate duration in hours
        clock_in = datetime.datetime.strptime(work_time.clock_in, '%Y-%m-%d %H:%M')
        clock_out = datetime.datetime.strptime(work_time.clock_out, '%Y-%m-%d %H:%M')
        duration = (clock_out - clock_in).total_seconds() / 3600
        
        # Add to appropriate counter based on type
        if work_time.type_of_worktime == 'sick_leave':
            sick_time += duration
            # Do NOT add to total_time
        elif work_time.type_of_worktime == 'vacation':
            vacation_time += duration
            # Do NOT add to total_time
        elif work_time.type_of_worktime == 'vab':
            vab_time += duration
            # Do NOT add to total_time
        else:  # Regular work time
            # Use calculate_ob_time for proper OB time calculation
            result = calculate_ob_time(work_time)
            
            # Add to total time - ONLY for regular work (including OB)
            total_time += result["total_time"]
            
            # Add to regular time
            regular_time += duration
            
            # Add OB times based on the pay type
            if work_time.pay_type.upper() == "OB1":
                ob1_time += result["ob_time"]
            elif work_time.pay_type.upper() == "OB2":
                ob2_time += result["ob_time"]
            elif work_time.pay_type.upper() == "OB3":
                ob3_time += result["ob_time"]
    
    # Prepare and return summary
    return {
        'total_time': round(total_time, 2),  # Only includes regular work + OB time
        'regular_time': round(regular_time, 2),
        'ob1_time': round(ob1_time, 2),
        'ob2_time': round(ob2_time, 2),
        'ob3_time': round(ob3_time, 2),
        'sick_time': round(sick_time, 2),
        'vacation_time': round(vacation_time, 2),
        'vab_time': round(vab_time, 2),
        'date_range': {
            'start_date': start_date,
            'end_date': end_date
        }
    }
