#!/usr/bin/env python3
"""
Fetch daily Bart Torvik snapshot
Run this daily to collect historical data for backtesting

Usage: python3 fetch_torvik_daily.py
Cron:  0 6 * * * cd /home/jackson/Documents/MATLAB && python3 fetch_torvik_daily.py
"""

import json
import csv
import os
from urllib.request import urlopen, Request
from datetime import datetime

def get_season():
    now = datetime.now()
    return now.year + 1 if now.month >= 10 else now.year

def fetch_torvik_json(season):
    url = f"https://barttorvik.com/{season}_team_results.json"
    headers = {
        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) Chrome/120.0.0.0',
        'Accept': 'application/json',
    }
    req = Request(url, headers=headers)
    with urlopen(req, timeout=60) as response:
        return json.loads(response.read().decode('utf-8'))

def main():
    today = datetime.now().strftime('%Y-%m-%d')
    season = get_season()

    script_dir = os.path.dirname(os.path.abspath(__file__))
    snapshots_dir = os.path.join(script_dir, 'torvik_snapshots')

    # Create snapshots directory if needed
    os.makedirs(snapshots_dir, exist_ok=True)

    # Check if already fetched today
    csv_path = os.path.join(snapshots_dir, f'torvik_{today}.csv')
    if os.path.exists(csv_path):
        print(f"Already have snapshot for {today}")
        return

    print(f"Fetching Torvik data for {today}...")

    try:
        data = fetch_torvik_json(season)
    except Exception as e:
        print(f"Error fetching data: {e}")
        return

    # Parse all teams (not just Power 5 - save everything for flexibility)
    teams = []
    conf_map = {'Big Ten': 'B10', 'Big 12': 'B12', 'Big East': 'BE'}

    for team in data:
        if not isinstance(team, list) or len(team) < 45:
            continue

        try:
            conf = team[2]
            if conf in conf_map:
                conf = conf_map[conf]

            teams.append({
                'date': today,
                'rank': team[0],
                'team': team[1],
                'conf': conf,
                'record': team[3],
                'adjO': round(team[4], 2),
                'adjD': round(team[6], 2),
                'barthag': round(team[8], 4),
                'adjT': round(team[44], 2) if len(team) > 44 else 68.0,
                'luck': round(team[33], 4) if len(team) > 33 else 0,
                'sos': round(team[41], 2) if len(team) > 41 else 0,
                'hca': round(team[29] - team[23], 2) if len(team) > 29 else 3.5,
            })
        except:
            continue

    # Save to CSV
    fieldnames = ['date', 'rank', 'team', 'conf', 'record', 'adjO', 'adjD', 'barthag', 'adjT', 'luck', 'sos', 'hca']

    with open(csv_path, 'w', newline='') as f:
        writer = csv.DictWriter(f, fieldnames=fieldnames)
        writer.writeheader()
        writer.writerows(teams)

    print(f"Saved {len(teams)} teams to {csv_path}")

    # Show summary
    power5 = {'SEC', 'B10', 'B12', 'ACC', 'BE'}
    p5_teams = [t for t in teams if t['conf'] in power5]
    print(f"Power 5 teams: {len(p5_teams)}")

    # List existing snapshots
    snapshots = sorted([f for f in os.listdir(snapshots_dir) if f.endswith('.csv')])
    print(f"\nTotal snapshots collected: {len(snapshots)}")
    if len(snapshots) <= 10:
        for s in snapshots:
            print(f"  {s}")
    else:
        print(f"  First: {snapshots[0]}")
        print(f"  Last:  {snapshots[-1]}")

if __name__ == "__main__":
    main()
