function betResults(varargin)
% BETRESULTS - Check yesterday's prediction results against actual outcomes
%
% Usage:
%   betResults()          - Check yesterday's games and show results
%   betResults('summary') - Show overall performance summary
%   betResults('export')  - Export results to CSV
%
% Examples:
%   betResults()          - Fetch scores and check yesterday's picks

    resultsFile = fullfile(fileparts(mfilename('fullpath')), 'betResultsData.mat');
    logFile = fullfile(fileparts(mfilename('fullpath')), 'betPredictionLog.mat');

    % Parse command
    if isempty(varargin)
        cmd = 'yesterday';
    else
        cmd = lower(varargin{1});
    end

    switch cmd
        case {'yesterday', 'update', 'check'}
            checkYesterdaysGames(resultsFile, logFile);
        case 'summary'
            showSummary(resultsFile);
        case 'export'
            exportResults(resultsFile);
        otherwise
            fprintf('Unknown command: %s\n', cmd);
            fprintf('Use: betResults() for yesterday, ''summary'', or ''export''\n');
    end
end

function checkYesterdaysGames(resultsFile, logFile)
    % Fetch final scores for yesterday's games

    yesterday = datestr(now - 1, 'yyyy-mm-dd');
    fprintf('Checking results for %s...\n\n', yesterday);

    % Load predictions
    if ~isfile(logFile)
        fprintf('No predictions found. Run cbbAnalyzer first.\n');
        return;
    end

    logged = load(logFile);
    predictions = logged.predictions;

    % Filter to yesterday only
    yesterdayPredictions = predictions(strcmp({predictions.date}, yesterday));

    if isempty(yesterdayPredictions)
        fprintf('No predictions logged for yesterday (%s).\n', yesterday);
        return;
    end

    fprintf('Found %d predictions for yesterday.\n\n', length(yesterdayPredictions));

    % Load existing results or create new
    if isfile(resultsFile)
        saved = load(resultsFile);
        results = saved.results;
    else
        results = struct('date', {}, 'awayTeam', {}, 'homeTeam', {}, ...
                        'predictedSpread', {}, 'bettingSpread', {}, ...
                        'predictedTotal', {}, 'bettingTotal', {}, ...
                        'actualAwayScore', {}, 'actualHomeScore', {}, ...
                        'actualSpread', {}, 'actualTotal', {}, ...
                        'spreadBet', {}, 'totalBet', {}, ...
                        'spreadResult', {}, 'totalResult', {}, ...
                        'spreadWin', {}, 'totalWin', {}, ...
                        'checked', {});
    end

    apiKey = '08edf5ff90d668ba1ab24f3a13a17e0b';
    newResults = 0;
    pendingGames = 0;

    for i = 1:length(yesterdayPredictions)
        p = yesterdayPredictions(i);

        % Skip if already checked
        alreadyChecked = false;
        for j = 1:length(results)
            if strcmp(results(j).date, p.date) && ...
               contains(results(j).awayTeam, getShortName(p.awayTeam)) && ...
               contains(results(j).homeTeam, getShortName(p.homeTeam)) && ...
               results(j).checked
                alreadyChecked = true;
                break;
            end
        end

        if alreadyChecked
            continue;
        end

        % Try to get final score
        [awayScore, homeScore, gameFinished] = fetchFinalScore(p.awayTeam, p.homeTeam, apiKey);

        if gameFinished
            idx = length(results) + 1;
            results(idx).date = p.date;
            results(idx).awayTeam = p.awayTeam;
            results(idx).homeTeam = p.homeTeam;
            results(idx).predictedSpread = p.predictedSpread;
            results(idx).bettingSpread = p.bettingSpread;
            results(idx).predictedTotal = p.predictedTotal;
            results(idx).bettingTotal = p.bettingTotal;
            results(idx).actualAwayScore = awayScore;
            results(idx).actualHomeScore = homeScore;
            results(idx).actualSpread = homeScore - awayScore;
            results(idx).actualTotal = awayScore + homeScore;

            % Determine spread bet result
            if ~isempty(p.recommendation)
                rec = p.recommendation;

                % Check spread bet
                if contains(rec, '+') || contains(rec, '-')
                    spreadParts = regexp(rec, '([+-]?\d+\.?\d*)', 'tokens');
                    if ~isempty(spreadParts)
                        bettingLine = str2double(spreadParts{1}{1});

                        if contains(rec, p.homeTeam) || contains(rec, getShortName(p.homeTeam))
                            results(idx).spreadBet = sprintf('%s %+.1f', getShortName(p.homeTeam), bettingLine);
                            homeCover = (homeScore + bettingLine) > awayScore;
                            results(idx).spreadWin = homeCover;
                            results(idx).spreadResult = ternary(homeCover, 'WIN', 'LOSS');
                        else
                            results(idx).spreadBet = sprintf('%s %+.1f', getShortName(p.awayTeam), bettingLine);
                            awayCover = (awayScore + bettingLine) > homeScore;
                            results(idx).spreadWin = awayCover;
                            results(idx).spreadResult = ternary(awayCover, 'WIN', 'LOSS');
                        end
                    else
                        results(idx).spreadBet = 'N/A';
                        results(idx).spreadWin = false;
                        results(idx).spreadResult = 'N/A';
                    end
                else
                    results(idx).spreadBet = 'No bet';
                    results(idx).spreadWin = false;
                    results(idx).spreadResult = 'N/A';
                end

                % Check total bet
                if contains(rec, 'OVER')
                    results(idx).totalBet = sprintf('OVER %.1f', p.bettingTotal);
                    overHit = (awayScore + homeScore) > p.bettingTotal;
                    results(idx).totalWin = overHit;
                    results(idx).totalResult = ternary(overHit, 'WIN', 'LOSS');
                elseif contains(rec, 'UNDER')
                    results(idx).totalBet = sprintf('UNDER %.1f', p.bettingTotal);
                    underHit = (awayScore + homeScore) < p.bettingTotal;
                    results(idx).totalWin = underHit;
                    results(idx).totalResult = ternary(underHit, 'WIN', 'LOSS');
                else
                    results(idx).totalBet = 'No bet';
                    results(idx).totalWin = false;
                    results(idx).totalResult = 'N/A';
                end
            else
                results(idx).spreadBet = 'No bet';
                results(idx).totalBet = 'No bet';
                results(idx).spreadWin = false;
                results(idx).totalWin = false;
                results(idx).spreadResult = 'N/A';
                results(idx).totalResult = 'N/A';
            end

            results(idx).checked = true;
            newResults = newResults + 1;

            fprintf('%s @ %s: %d-%d\n', getShortName(p.awayTeam), getShortName(p.homeTeam), awayScore, homeScore);
            fprintf('  Spread: %s -> %s\n', results(idx).spreadBet, results(idx).spreadResult);
            fprintf('  Total: %s -> %s\n\n', results(idx).totalBet, results(idx).totalResult);
        else
            pendingGames = pendingGames + 1;
            fprintf('%s @ %s: Game not finished yet\n', getShortName(p.awayTeam), getShortName(p.homeTeam));
        end
    end

    if newResults > 0
        save(resultsFile, 'results');
        fprintf('\nUpdated %d game results.\n', newResults);
    end

    if pendingGames > 0
        fprintf('\n%d games still in progress or not started.\n', pendingGames);
    end

    % Show yesterday's stats
    yesterdayResults = results(strcmp({results.date}, yesterday));
    if ~isempty(yesterdayResults)
        showQuickStats(yesterdayResults);
    end
end

function [awayScore, homeScore, finished] = fetchFinalScore(awayTeam, homeTeam, apiKey)
    awayScore = 0;
    homeScore = 0;
    finished = false;

    try
        url = sprintf('https://api.the-odds-api.com/v4/sports/basketball_ncaab/scores/?apiKey=%s&daysFrom=1', apiKey);
        options = weboptions('Timeout', 15, 'ContentType', 'json');
        data = webread(url, options);

        awayShort = lower(getShortName(awayTeam));
        homeShort = lower(getShortName(homeTeam));

        for i = 1:length(data)
            game = data(i);

            if ~game.completed
                continue;
            end

            gameAway = lower(game.away_team);
            gameHome = lower(game.home_team);

            if (contains(gameAway, awayShort) || contains(awayShort, gameAway)) && ...
               (contains(gameHome, homeShort) || contains(homeShort, gameHome))

                if isfield(game, 'scores') && ~isempty(game.scores)
                    for j = 1:length(game.scores)
                        scoreEntry = game.scores(j);
                        if contains(lower(scoreEntry.name), awayShort) || contains(awayShort, lower(scoreEntry.name))
                            awayScore = scoreEntry.score;
                        elseif contains(lower(scoreEntry.name), homeShort) || contains(homeShort, lower(scoreEntry.name))
                            homeScore = scoreEntry.score;
                        end
                    end
                    finished = true;
                    return;
                end
            end
        end
    catch
        % Game might not be finished yet
    end
end

function showQuickStats(results)
    spreadWins = sum([results.spreadWin]);
    spreadTotal = sum(~strcmp({results.spreadResult}, 'N/A'));

    totalWins = sum([results.totalWin]);
    totalTotal = sum(~strcmp({results.totalResult}, 'N/A'));

    fprintf('\n--- Yesterday''s Stats ---\n');
    if spreadTotal > 0
        fprintf('Spreads: %d-%d (%.1f%%)\n', spreadWins, spreadTotal - spreadWins, 100*spreadWins/spreadTotal);
    end
    if totalTotal > 0
        fprintf('Totals: %d-%d (%.1f%%)\n', totalWins, totalTotal - totalWins, 100*totalWins/totalTotal);
    end
end

function showSummary(resultsFile)
    if ~isfile(resultsFile)
        fprintf('No results data found. Run betResults() first.\n');
        return;
    end

    saved = load(resultsFile);
    results = saved.results;

    if isempty(results)
        fprintf('No results recorded yet.\n');
        return;
    end

    fprintf('\n');
    fprintf('========== BETTING PERFORMANCE SUMMARY ==========\n\n');

    spreadBets = results(~strcmp({results.spreadResult}, 'N/A'));
    if ~isempty(spreadBets)
        wins = sum([spreadBets.spreadWin]);
        losses = length(spreadBets) - wins;
        pct = 100 * wins / length(spreadBets);
        roi = 100 * (wins * (100/110) - losses) / length(spreadBets);

        fprintf('SPREAD BETS:\n');
        fprintf('  Record: %d-%d (%.1f%%)\n', wins, losses, pct);
        fprintf('  ROI: %+.1f%%\n\n', roi);
    end

    totalBets = results(~strcmp({results.totalResult}, 'N/A'));
    if ~isempty(totalBets)
        wins = sum([totalBets.totalWin]);
        losses = length(totalBets) - wins;
        pct = 100 * wins / length(totalBets);
        roi = 100 * (wins * (100/110) - losses) / length(totalBets);

        fprintf('TOTAL BETS:\n');
        fprintf('  Record: %d-%d (%.1f%%)\n', wins, losses, pct);
        fprintf('  ROI: %+.1f%%\n\n', roi);
    end

    fprintf('RECENT RESULTS (Last 10):\n');
    numShow = min(10, length(results));
    for i = length(results):-1:length(results)-numShow+1
        r = results(i);
        fprintf('  %s: %s @ %s (%d-%d) | Spread: %s | Total: %s\n', ...
            r.date, getShortName(r.awayTeam), getShortName(r.homeTeam), ...
            r.actualAwayScore, r.actualHomeScore, ...
            r.spreadResult, r.totalResult);
    end
end

function exportResults(resultsFile)
    if ~isfile(resultsFile)
        fprintf('No results data found.\n');
        return;
    end

    saved = load(resultsFile);
    results = saved.results;

    if isempty(results)
        fprintf('No results to export.\n');
        return;
    end

    outputFile = fullfile(fileparts(resultsFile), 'BetResults.csv');

    fid = fopen(outputFile, 'w');
    fprintf(fid, 'Date,AwayTeam,HomeTeam,PredSpread,BetSpread,PredTotal,BetTotal,');
    fprintf(fid, 'AwayScore,HomeScore,ActualSpread,ActualTotal,');
    fprintf(fid, 'SpreadBet,SpreadResult,TotalBet,TotalResult\n');

    for i = 1:length(results)
        r = results(i);
        fprintf(fid, '%s,%s,%s,%.1f,%.1f,%.1f,%.1f,%d,%d,%.1f,%d,%s,%s,%s,%s\n', ...
            r.date, r.awayTeam, r.homeTeam, ...
            r.predictedSpread, r.bettingSpread, r.predictedTotal, r.bettingTotal, ...
            r.actualAwayScore, r.actualHomeScore, r.actualSpread, r.actualTotal, ...
            r.spreadBet, r.spreadResult, r.totalBet, r.totalResult);
    end

    fclose(fid);
    fprintf('Results exported to: %s\n', outputFile);
end

function result = ternary(condition, trueVal, falseVal)
    if condition
        result = trueVal;
    else
        result = falseVal;
    end
end

function shortName = getShortName(fullName)
    parts = strsplit(fullName, ' ');
    if length(parts) >= 2
        if any(strcmpi(parts{1}, {'North', 'South', 'East', 'West', 'New', 'San', 'St.', 'Notre'}))
            if length(parts) >= 3
                shortName = strjoin(parts(1:2), ' ');
            else
                shortName = parts{1};
            end
        else
            shortName = parts{1};
        end
    else
        shortName = fullName;
    end
end
