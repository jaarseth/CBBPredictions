# CBB Efficiency Analyzer

A MATLAB-based college basketball betting analyzer that uses Bart Torvik efficiency metrics and real-time odds to identify value bets.

## Required Files

```
cbbAnalyzer.m          - Main analyzer program
cbb_efficiency_data.csv - Team efficiency data (auto-generated)
fetch_torvik_data.py   - Python script to update Torvik data
viewCBBRankings.m      - View team rankings (optional)
```

## Requirements

- **MATLAB** R2019b or later (uses `webread`, `readtable`)
- **Python 3** (for updating Torvik data)
- **The Odds API Key** (free) - Get one at https://the-odds-api.com/

## Setup Instructions

### 1. Get an Odds API Key

1. Go to https://the-odds-api.com/
2. Click "Get API Key" (free tier gives 500 requests/month)
3. Save your API key

### 2. Configure the API Key

In MATLAB, run:
```matlab
% Create the API key file
fid = fopen('odds_api_key.txt', 'w');
fprintf(fid, 'YOUR_API_KEY_HERE');
fclose(fid);
```

Or manually create a file named `odds_api_key.txt` in the same folder as `cbbAnalyzer.m` containing only your API key.

### 3. Update Team Efficiency Data

Run the Python script to fetch the latest Bart Torvik data:

```bash
python3 fetch_torvik_data.py
```

This creates/updates `cbb_efficiency_data.csv` with current efficiency ratings for all Power 5 teams.

### 4. Run the Analyzer

In MATLAB:
```matlab
cbbAnalyzer
```

## What It Does

1. **Fetches today's games** from The Odds API (Power 5 conference games only)
2. **Loads efficiency data** from Bart Torvik (AdjO, AdjD, tempo, etc.)
3. **Predicts scores** using adjusted efficiency metrics and home court advantage
4. **Identifies value bets** where the model disagrees with betting lines by 2+ points
5. **Tracks results** from previous day's predictions

## Output

- **Console output** showing analysis for each game
- **CSV file** (`BetResults(MM-DD-YY).csv`) with all predictions and metrics
- **Yesterday's results** showing win/loss record for spread bets

## Confidence Levels

- **High**: 4+ point edge on spread
- **Medium**: 3-4 point edge on spread
- **Low**: 2-3 point edge (not tracked in results)

## Updating Data

Run the Python script periodically to get fresh Torvik data:

```bash
python3 fetch_torvik_data.py
```

Then delete the cache file if it exists:
```bash
rm cbb_efficiency_cache.mat
```

## Files Generated

- `BetResults(MM-DD-YY).csv` - Daily prediction exports
- `cbb_efficiency_cache.mat` - Cached efficiency data (auto-generated)
- `odds_api_key.txt` - Your API key (you create this)

## Viewing Rankings

To view current team rankings:
```matlab
viewCBBRankings()              % Top 25 overall
viewCBBRankings('SEC')         % SEC teams only
viewCBBRankings('offense')     % Sort by offensive efficiency
viewCBBRankings('team', 'Duke') % Look up specific team
```

## Troubleshooting

**"No API key found"**: Create `odds_api_key.txt` with your Odds API key

**"No efficiency data"**: Run `python3 fetch_torvik_data.py` to generate the CSV

**Stale data**: Delete `cbb_efficiency_cache.mat` and re-run the analyzer

**Bot protection errors**: The Python script bypasses Torvik's bot protection; the MATLAB version may not work directly
