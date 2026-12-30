import datetime

def parse_date_string(date_str, format='%Y-%m-%d %H:%M'):
    """Parse a date string to a datetime object."""
    try:
        return datetime.datetime.strptime(date_str, format)
    except ValueError:
        return None

def format_date(date_obj, format='%Y-%m-%d %H:%M'):
    """Format a datetime object to a string."""
    return date_obj.strftime(format)

def get_date_only(date_str):
    """Extract date part from a datetime string."""
    try:
        dt = datetime.datetime.strptime(date_str, '%Y-%m-%d %H:%M')
        return dt.date()
    except ValueError:
        return None

def get_time_only(date_str):
    """Extract time part from a datetime string."""
    try:
        dt = datetime.datetime.strptime(date_str, '%Y-%m-%d %H:%M')
        return dt.time()
    except ValueError:
        return None

def calculate_work_time(clock_in, clock_out):
    """
    Calculate the duration between clock in and clock out times
    
    Args:
        clock_in: DateTime string in format 'YYYY-MM-DD HH:MM'
        clock_out: DateTime string in format 'YYYY-MM-DD HH:MM'
        
    Returns:
        float: Hours worked
    """
    try:
        start_time = datetime.datetime.strptime(clock_in, '%Y-%m-%d %H:%M')
        end_time = datetime.datetime.strptime(clock_out, '%Y-%m-%d %H:%M')
        duration = end_time - start_time
        hours = duration.total_seconds() / 3600
        return hours
    except Exception as e:
        from extensions import logging
        logging.error(f"Error calculating work time: {e}")
        return 0.0

def calculate_work_schedule_time(start_time, end_time):
    """
    Calculate the duration between start and end times for a work schedule
    
    Args:
        start_time: Time string in format 'HH:MM'
        end_time: Time string in format 'HH:MM'
        
    Returns:
        float: Scheduled hours
    """
    try:
        if not start_time or not end_time:
            return 0.0
            
        # Use a reference date to create datetime objects for time calculation
        ref_date = datetime.datetime.now().date()
        start_datetime = datetime.datetime.combine(ref_date, datetime.datetime.strptime(start_time, '%H:%M').time())
        end_datetime = datetime.datetime.combine(ref_date, datetime.datetime.strptime(end_time, '%H:%M').time())
        
        # Handle overnight shifts
        if end_datetime < start_datetime:
            end_datetime += datetime.timedelta(days=1)
            
        duration = end_datetime - start_datetime
        hours = duration.total_seconds() / 3600
        return hours
    except Exception as e:
        from extensions import logging
        logging.error(f"Error calculating work schedule time: {e}")
        return 0.0