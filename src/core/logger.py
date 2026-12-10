"""
Instaloader GUI Wrapper - Logging System
=======================================

This module provides unified logging functionality for the application with support for GUI display,
file output, and console output. It implements a centralized logging system that ensures log entries
are consistently formatted and properly displayed across all application components.

The module includes specialized log handlers for different output targets:
- File logging with immediate flushing to ensure logs are saved even on application crash
- Console logging with Unicode character handling to prevent display issues
- GUI integration for displaying log messages in the application interface

Features:
- Thread-safe logging implementation
- Color-coded log levels for improved readability
- Support for non-ASCII characters in log messages
- Singleton logger instance for application-wide use
- Automatic cleanup on application exit

Classes:
    GUILogHandler: Custom log handler that emits Qt signals for GUI display
    FileHandlerWithFlush: Enhanced file handler with immediate flush after each log entry
    SafeConsoleHandler: Console handler with Unicode character handling

Author: @marhensa
Version: 1.4.1
License: MIT License

Copyright (c) 2026 marhensa

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files, to deal in the Software
without restriction, including rights to use, copy, modify, merge, publish,
and/or distribute copies of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND.
"""
import logging
import os
import atexit
import sys
import tempfile
from logging.handlers import RotatingFileHandler
from PyQt6.QtCore import pyqtSignal

class FileHandlerWithFlush(RotatingFileHandler):
    """
    File handler that flushes after each record and rotates by size.

    Ensures logs are written to disk even if application crashes, without
    growing the log file indefinitely (5 MB x 3 backups by default).
    """
    def __init__(self, filename, mode='a', maxBytes=5 * 1024 * 1024, backupCount=3, delay=False, encoding='utf-8'):
        super().__init__(filename, mode=mode, maxBytes=maxBytes, backupCount=backupCount, delay=delay, encoding=encoding)

    def emit(self, record):
        """
        Write log record to file and flush immediately.

        Args:
            record: Log record object containing message details
        """
        super().emit(record)
        self.flush()

class SafeConsoleHandler(logging.StreamHandler):
    """
    Console handler with enhanced Unicode character handling.
    Prevents crashes on Windows consoles that can't display certain characters.
    """
    def emit(self, record):
        """
        Write log record to console with Unicode character handling.
        
        Args:
            record: Log record object containing message details
        """
        try:
            msg = self.format(record)
            stream = self.stream
            # Handle Unicode characters safely for Windows console
            try:
                stream.write(msg + self.terminator)
            except UnicodeEncodeError:
                # Fall back to ASCII representation for problematic Unicode
                safe_msg = msg.encode('ascii', 'backslashreplace').decode('ascii')
                stream.write(safe_msg + self.terminator)
            self.flush()
        except Exception:
            self.handleError(record)
        
# Singleton logger instance for application-wide use
_logger_instance = None

LOG_FILENAME = "instagram_downloader.log"


def _candidate_log_dirs():
    """Directories where the log may live, most desirable first."""
    if getattr(sys, 'frozen', False):
        # Frozen build: an AppImage's own directory, or the executable's directory
        if 'APPIMAGE' in os.environ:
            app_dir = os.path.dirname(os.environ['APPIMAGE'])
        else:
            app_dir = os.path.dirname(sys.executable)
    else:
        # Running from source: the project root (src/core/logger.py -> project).
        # APPIMAGE may be inherited from a parent AppImage and must be ignored.
        app_dir = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

    yield app_dir
    if os.name == 'nt':
        local_appdata = os.environ.get('LOCALAPPDATA') or os.path.expanduser('~')
        yield os.path.join(local_appdata, 'Instaloader GUI Wrapper', 'logs')
    elif sys.platform == 'darwin':
        yield os.path.join(os.path.expanduser('~'), 'Library', 'Logs', 'instaloader-gui-wrapper')
    else:
        state_home = os.environ.get('XDG_STATE_HOME') or os.path.join(os.path.expanduser('~'), '.local', 'state')
        yield os.path.join(state_home, 'instaloader-gui-wrapper')
    yield tempfile.gettempdir()


def _resolve_log_file_path():
    """Pick the first writable location for the log file.

    AppImages run from a read-only squashfs mount, and a PyInstaller onefile
    executable unpacks into a temporary directory that is deleted on exit. In
    both cases a path derived from __file__ would lose the log, so the log
    goes next to the AppImage/executable, with state/temp dirs as fallback.

    Returns:
        str: Path of a writable log file, or None if nothing is writable.
    """
    for directory in _candidate_log_dirs():
        path = os.path.join(directory, LOG_FILENAME)
        try:
            os.makedirs(directory, exist_ok=True)
            with open(path, 'a', encoding='utf-8'):
                pass
            return path
        except OSError:
            continue
    return None



def setup_logger():
    """
    Configure and initialize the application logger with console and file handlers.
    
    Sets up the main application logger with appropriate handlers and formatters.
    Creates both file and console outputs with proper encoding and error handling.
    
    Returns:
        logging.Logger: Configured logger instance
    """
    global _logger_instance
    
    # Return existing logger if already initialized
    if _logger_instance is not None:
        return _logger_instance
    
    # Create and configure logger
    logger = logging.getLogger("instagram_downloader")
    logger.setLevel(logging.INFO)
    
    # Remove any existing handlers to prevent duplicates
    if logger.handlers:
        for handler in logger.handlers:
            logger.removeHandler(handler)
    
    # Configure log file path next to the AppImage/executable (writable), not
    # inside the read-only or temporary directory the app itself runs from.
    log_file_path = _resolve_log_file_path()
    
    if log_file_path:
        # Create and add file handler with immediate flushing
        file_handler = FileHandlerWithFlush(log_file_path, mode='a', delay=False, encoding='utf-8')
        file_handler.setFormatter(
            logging.Formatter('%(asctime)s - %(levelname)s - %(message)s')
        )
        logger.addHandler(file_handler)
    else:
        log_file_path = "(no writable location, file logging disabled)"
    
    # Create and add console handler with Unicode safety
    console_handler = SafeConsoleHandler(sys.stdout)
    console_handler.setFormatter(
        logging.Formatter('%(asctime)s - %(levelname)s - %(message)s')
    )
    
    logger.addHandler(console_handler)
    
    # Register cleanup function to ensure logs are flushed on exit
    def cleanup():
        """Close and flush log handlers on application exit."""
        logger.info("Application shutting down - closing log handlers")
        for handler in logger.handlers:
            handler.flush()
            handler.close()
    
    atexit.register(cleanup)
    
    # Verify logging is working
    logger.info("Logger initialized")
    logger.info(f"Log file: {log_file_path}")
    
    # Store singleton instance
    _logger_instance = logger
    return logger

def get_logger():
    """
    Get the singleton logger instance, creating it if needed.
    
    This function provides access to the application-wide logger instance,
    ensuring that the same logger is used throughout the application.
    
    Returns:
        logging.Logger: The application-wide logger instance
    """
    global _logger_instance
    if _logger_instance is None:
        return setup_logger()
    return _logger_instance

