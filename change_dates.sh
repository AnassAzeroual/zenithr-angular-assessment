#!/bin/bash

# Ensure the script is called with correct arguments
if [ "$#" -ne 2 ]; then
    echo "Usage: ./change_dates.sh <start_date> <end_date>"
    echo "Example: ./change_dates.sh 2023-01-01 2023-12-31"
    exit 1
fi

NEW_START_DATE_STR=$1
NEW_END_DATE_STR=$2

# Validate date format
if ! date -d "$NEW_START_DATE_STR" &>/dev/null || ! date -d "$NEW_END_DATE_STR" &>/dev/null; then
    echo "Error: Invalid date format. Please use YYYY-MM-DD."
    exit 1
fi

# Convert dates to seconds since the epoch for calculations
NEW_START_DATE_SECONDS=$(date -d "$NEW_START_DATE_STR" +%s)
NEW_END_DATE_SECONDS=$(date -d "$NEW_END_DATE_STR" +%s)

# Check if the end date is after the start date
if [ "$NEW_START_DATE_SECONDS" -ge "$NEW_END_DATE_SECONDS" ]; then
    echo "Error: The end date must be after the start date."
    exit 1
fi

# Get the original commit history's date range
OLD_START_DATE_STR=$(git log --reverse --format="%ad" --date=iso-strict HEAD | head -n 1 | sed 's/ +[0-9]*//')
OLD_END_DATE_STR=$(git log -1 --format="%ad" --date=iso-strict HEAD | sed 's/ +[0-9]*//')

if [ -z "$OLD_START_DATE_STR" ] || [ -z "$OLD_END_DATE_STR" ]; then
    echo "Error: Could not retrieve original commit dates. Is your repository empty?"
    exit 1
fi

OLD_START_DATE_SECONDS=$(date -d "$OLD_START_DATE_STR" +%s)
OLD_END_DATE_SECONDS=$(date -d "$OLD_END_DATE_STR" +%s)

# Calculate durations
ORIGINAL_DURATION=$((OLD_END_DATE_SECONDS - OLD_START_DATE_SECONDS))
NEW_DURATION=$((NEW_END_DATE_SECONDS - NEW_START_DATE_SECONDS))

echo "Original timeline: $(date -d "@$OLD_START_DATE_SECONDS" +%Y-%m-%d) to $(date -d "@$OLD_END_DATE_SECONDS" +%Y-%m-%d)"
echo "New timeline:      $(date -d "@$NEW_START_DATE_SECONDS" +%Y-%m-%d) to $(date -d "@$NEW_END_DATE_SECONDS" +%Y-%m-%d)"
echo "------------------------------"

# The core command to rewrite the history
# We use a custom date filter to calculate the new proportional date
# git-filter-repo requires a fresh clone, so we use --force
git filter-repo --force --date-callback '
    # The original date is passed to stdin
    read -r original_date

    # The original date is in the format "YYYY-MM-DD HH:MM:SS"
    # Convert it to seconds since epoch
    original_date_seconds=$(date -d "$original_date" +%s)

    # Calculate time passed from the start of the original history
    time_passed=$((original_date_seconds - '$OLD_START_DATE_SECONDS'))

    # If the original duration is zero (single commit), use the new start date
    if [ '$ORIGINAL_DURATION' -eq 0 ]; then
        new_date_seconds='$NEW_START_DATE_SECONDS'
    else
        # Calculate the proportional time passed
        # awk is used for floating point arithmetic
        new_date_seconds=$(awk "BEGIN {print int($NEW_START_DATE_SECONDS + ($time_passed / '$ORIGINAL_DURATION') * '$NEW_DURATION')}")
    fi

    # Format the new date and output it
    date -d "@$new_date_seconds" +%Y-%m-%d\ %H:%M:%S\ +0000
'

echo "------------------------------"
echo "Commit dates have been rewritten. You will need to force push to update the remote repository."
echo "Example: git push --force"