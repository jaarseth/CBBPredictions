#!/usr/bin/env python3
"""
Fetch Bart Torvik data for Power 5 teams
Usage: python3 fetch_torvik_data.py

Array indices from Torvik JSON:
[0]=rank, [1]=team, [2]=conf, [3]=record, [4]=adjoe, [5]=adjoe_rk,
[6]=adjde, [7]=adjde_rk, [8]=barthag, [9]=barthag_rk,
[23]=road_adjoe, [29]=home_adjoe, [30]=home_adjde,
[33]=luck, [41]=sos, [44]=adjt
"""

import json
import csv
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
    print(f"Fetching: {url}")
    req = Request(url, headers=headers)
    with urlopen(req, timeout=60) as response:
        return json.loads(response.read().decode('utf-8'))

def parse_teams(data):
    """Parse team data from Torvik JSON array format"""

    # Power 5 + WCC (for Gonzaga, Washington St, etc.)
    power5 = {'SEC', 'B10', 'B12', 'ACC', 'BE', 'Big Ten', 'Big 12', 'Big East', 'WCC'}
    conf_map = {'Big Ten': 'B10', 'Big 12': 'B12', 'Big East': 'BE'}

    teams = []

    for team in data:
        try:
            if not isinstance(team, list) or len(team) < 45:
                continue

            # Get conference from index 2
            conf = team[2]
            if conf not in power5:
                continue

            # Map conference names
            if conf in conf_map:
                conf = conf_map[conf]

            # Only keep Power 5 + WCC
            if conf not in {'SEC', 'B10', 'B12', 'ACC', 'BE', 'WCC'}:
                continue

            # Extract values from known indices
            rank = team[0]
            name = team[1]
            record = team[3]
            adjO = team[4]
            adjD = team[6]
            barthag = team[8]

            # Additional stats from later indices
            road_adjoe = team[23] if len(team) > 23 else adjO
            home_adjoe = team[29] if len(team) > 29 else adjO
            luck = team[33] if len(team) > 33 else 0
            sos = team[41] if len(team) > 41 else 0
            adjT = team[44] if len(team) > 44 else 68

            # Calculate HCA (home court advantage) = home efficiency - road efficiency
            hca = home_adjoe - road_adjoe if home_adjoe and road_adjoe else 3.5

            teams.append({
                'Team': name,
                'Conf': conf,
                'AdjO': round(adjO, 1),
                'AdjD': round(adjD, 1),
                'AdjT': round(adjT, 1),
                'Record': record,
                'Rank': rank,
                'Barthag': round(barthag, 3),
                'SOS': round(sos, 2),
                'Luck': round(luck, 3),
                'HCA': round(hca, 1)
            })

        except Exception as e:
            continue

    teams.sort(key=lambda x: x['Rank'])
    return teams

def save_csv(teams, filename):
    fieldnames = ['Team', 'Conf', 'AdjO', 'AdjD', 'AdjT', 'Record', 'Rank', 'Barthag', 'SOS', 'Luck', 'HCA']
    with open(filename, 'w', newline='') as f:
        writer = csv.DictWriter(f, fieldnames=fieldnames)
        writer.writeheader()
        writer.writerows(teams)
    print(f"\nSaved {len(teams)} teams to {filename}")

def main():
    print("=" * 50)
    print("  BART TORVIK DATA FETCHER")
    print("=" * 50)

    season = get_season()
    print(f"\nFetching {season} season data...")

    try:
        data = fetch_torvik_json(season)
        print(f"Got {len(data)} total teams")

        teams = parse_teams(data)
        print(f"Filtered to {len(teams)} Power 5 teams")

        if teams:
            import os
            script_dir = os.path.dirname(os.path.abspath(__file__))

            # Save main CSV for MATLAB
            csv_path = os.path.join(script_dir, 'cbb_efficiency_data.csv')
            save_csv(teams, csv_path)

            # Save daily snapshot
            snapshot_dir = os.path.join(script_dir, 'torvik_snapshots')
            os.makedirs(snapshot_dir, exist_ok=True)
            today = datetime.now().strftime('%Y-%m-%d')
            snapshot_path = os.path.join(snapshot_dir, f'torvik_{today}.csv')
            save_csv(teams, snapshot_path)

            print("\n--- Top 15 Power 5 Teams ---")
            print(f"{'Rk':<4} {'Team':<18} {'Conf':<5} {'Rec':<7} {'AdjO':<7} {'AdjD':<7} {'AdjT':<6} {'HCA':<6} {'SOS':<6}")
            print("-" * 75)
            for t in teams[:15]:
                print(f"{t['Rank']:<4} {t['Team']:<18} {t['Conf']:<5} {t['Record']:<7} {t['AdjO']:<7} {t['AdjD']:<7} {t['AdjT']:<6} {t['HCA']:<6} {t['SOS']:<6}")

            print("\n--- Sample HCA Values ---")
            hca_samples = [(t['Team'], t['HCA']) for t in teams if t['HCA'] != 3.5][:10]
            for name, hca in hca_samples:
                print(f"  {name}: {hca}")

            print("\nDone! Now delete the MATLAB cache and reload:")
            print("  rm ~/Documents/MATLAB/cbb_efficiency_cache.mat")
            print("  Then run cbbAnalyzer() in MATLAB")
        else:
            print("\nNo teams found!")

    except Exception as e:
        print(f"Error: {e}")
        import traceback
        traceback.print_exc()

if __name__ == "__main__":
    main()
