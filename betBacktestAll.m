function betBacktestAll()
% BETBACKTESTALL - Analyze all historical bet results against actual scores
%
% Scans for all BetResults CSV files and compares spread predictions
% against actual game outcomes using ESPN's free API.
%
% Usage: betBacktestAll()

    fprintf('\n============================================\n');
    fprintf('   CBB BETTING MODEL BACKTEST\n');
    fprintf('============================================\n\n');

    % Find all BetResults files
    scriptDir = fileparts(mfilename('fullpath'));
    parentDir = fileparts(scriptDir);

    % Search both directories for BetResults files
    files1 = dir(fullfile(scriptDir, 'BetResults(*.csv'));
    files2 = dir(fullfile(parentDir, 'BetResults(*.csv'));

    % Combine and get full paths
    allFiles = {};
    for i = 1:length(files1)
        allFiles{end+1} = fullfile(scriptDir, files1(i).name);
    end
    for i = 1:length(files2)
        allFiles{end+1} = fullfile(parentDir, files2(i).name);
    end

    if isempty(allFiles)
        fprintf('No BetResults files found.\n');
        return;
    end

    % Sort files by date
    dates = {};
    for i = 1:length(allFiles)
        [~, name, ~] = fileparts(allFiles{i});
        dateMatch = regexp(name, '\((\d{2}-\d{2}-\d{2})\)', 'tokens');
        if ~isempty(dateMatch)
            dates{i} = dateMatch{1}{1};
        else
            dates{i} = '';
        end
    end
    [~, sortIdx] = sort(dates);
    allFiles = allFiles(sortIdx);
    dates = dates(sortIdx);

    fprintf('Found %d BetResults files\n\n', length(allFiles));

    % Initialize tracking structures
    results = struct();
    results.High = struct('wins', 0, 'losses', 0, 'pushes', 0, 'bets', {{}});
    results.Medium = struct('wins', 0, 'losses', 0, 'pushes', 0, 'bets', {{}});
    results.Low = struct('wins', 0, 'losses', 0, 'pushes', 0, 'bets', {{}});

    dailyResults = {};

    % Process each file
    for f = 1:length(allFiles)
        filePath = allFiles{f};
        dateStr = dates{f};

        if isempty(dateStr)
            continue;
        end

        % Parse date for ESPN API (needs YYYYMMDD format)
        dateParts = strsplit(dateStr, '-');
        espnDate = sprintf('20%s%s%s', dateParts{3}, dateParts{1}, dateParts{2});
        displayDate = sprintf('%s/%s/%s', dateParts{1}, dateParts{2}, dateParts{3});

        fprintf('Processing %s...\n', displayDate);

        % Read the CSV
        try
            data = readtable(filePath, 'TextType', 'string', 'Delimiter', ',');
        catch ME
            fprintf('  Error reading file: %s\n', ME.message);
            continue;
        end

        if isempty(data) || height(data) == 0
            fprintf('  No data in file\n');
            continue;
        end

        % Fetch scores from ESPN
        scores = fetchScoresForDate(espnDate);

        if isempty(scores)
            fprintf('  Could not fetch scores (games may not be final yet)\n');
            continue;
        end

        fprintf('  Found %d final games from ESPN\n', length(scores));

        % Track daily record
        dayRecord = struct('date', displayDate, 'High', [0 0], 'Medium', [0 0], 'Low', [0 0]);

        % Process each row with a spread bet
        for i = 1:height(data)
            rec = '';
            conf = '';

            if ismember('Recommendation', data.Properties.VariableNames)
                recVal = data.Recommendation(i);
                if ~ismissing(recVal)
                    rec = strtrim(char(recVal));
                end
            end
            if ismember('Confidence', data.Properties.VariableNames)
                confVal = data.Confidence(i);
                if ~ismissing(confVal)
                    conf = strtrim(char(confVal));
                end
            end

            % Skip if no spread bet (only over/under or empty)
            if isempty(conf) || isempty(rec)
                continue;
            end

            % Skip Low confidence bets - not worth tracking
            if strcmpi(conf, 'Low')
                continue;
            end

            % Check if there's actually a spread bet (not just over/under)
            hasSpreadBet = ~isempty(regexp(rec, '^[A-Za-z].*[+-]\d', 'once'));
            if ~hasSpreadBet
                continue;
            end

            % Get team names
            awayTeam = char(data.AwayTeam(i));
            homeTeam = char(data.HomeTeam(i));

            fprintf('    [DEBUG] %s @ %s (%s conf)\n', awayTeam, homeTeam, conf);

            % Find the game score
            [awayScore, homeScore, found] = findGameScore(scores, awayTeam, homeTeam);

            if ~found
                fprintf('    [SKIP] Could not find score for: %s @ %s\n', awayTeam, homeTeam);
                continue;
            end

            % Parse the spread bet
            spreadPart = strtrim(regexp(rec, '^[^|]+', 'match', 'once'));
            tokens = regexp(spreadPart, '(.+?)\s+([+-][\d.]+)$', 'tokens');

            if isempty(tokens)
                continue;
            end

            betTeam = strtrim(tokens{1}{1});
            betLine = str2double(tokens{1}{2});

            % Determine if bet covered
            if containsTeamName(betTeam, homeTeam)
                % Bet on home team
                margin = homeScore - awayScore;
                covered = (margin + betLine) > 0;
                push = (margin + betLine) == 0;
                betDisplay = sprintf('%s %+.1f', getShortName(homeTeam), betLine);
            else
                % Bet on away team
                margin = awayScore - homeScore;
                covered = (margin + betLine) > 0;
                push = (margin + betLine) == 0;
                betDisplay = sprintf('%s %+.1f', getShortName(awayTeam), betLine);
            end

            % Record result
            actualMargin = awayScore - homeScore;
            betInfo = struct('date', displayDate, 'away', awayTeam, 'home', homeTeam, ...
                            'awayScore', awayScore, 'homeScore', homeScore, ...
                            'bet', betDisplay, 'covered', covered, 'push', push, ...
                            'margin', actualMargin);

            if push
                results.(conf).pushes = results.(conf).pushes + 1;
            elseif covered
                results.(conf).wins = results.(conf).wins + 1;
                dayRecord.(conf)(1) = dayRecord.(conf)(1) + 1;
            else
                results.(conf).losses = results.(conf).losses + 1;
                dayRecord.(conf)(2) = dayRecord.(conf)(2) + 1;
            end

            results.(conf).bets{end+1} = betInfo;
        end

        dailyResults{end+1} = dayRecord;

        % Print daily summary
        totalW = dayRecord.High(1) + dayRecord.Medium(1) + dayRecord.Low(1);
        totalL = dayRecord.High(2) + dayRecord.Medium(2) + dayRecord.Low(2);
        fprintf('  %s: %d-%d', displayDate, totalW, totalL);
        if dayRecord.High(1) + dayRecord.High(2) > 0
            fprintf(' (High: %d-%d)', dayRecord.High(1), dayRecord.High(2));
        end
        fprintf('\n');
    end

    % Print overall summary
    fprintf('\n============================================\n');
    fprintf('           OVERALL RESULTS\n');
    fprintf('============================================\n\n');

    totalWins = 0;
    totalLosses = 0;
    totalPushes = 0;

    confLevels = {'High', 'Medium', 'Low'};

    for c = 1:length(confLevels)
        conf = confLevels{c};
        w = results.(conf).wins;
        l = results.(conf).losses;
        p = results.(conf).pushes;
        total = w + l;

        totalWins = totalWins + w;
        totalLosses = totalLosses + l;
        totalPushes = totalPushes + p;

        if total > 0
            pct = 100 * w / total;
            fprintf('%s Confidence: %d-%d', conf, w, l);
            if p > 0
                fprintf('-%d', p);
            end
            fprintf(' (%.1f%%)\n', pct);
        else
            fprintf('%s Confidence: No bets\n', conf);
        end
    end

    fprintf('\n');
    totalBets = totalWins + totalLosses;
    if totalBets > 0
        fprintf('TOTAL: %d-%d', totalWins, totalLosses);
        if totalPushes > 0
            fprintf('-%d', totalPushes);
        end
        fprintf(' (%.1f%%)\n', 100 * totalWins / totalBets);
    end

    % Print daily breakdown
    fprintf('\n============================================\n');
    fprintf('           DAILY BREAKDOWN\n');
    fprintf('============================================\n\n');

    fprintf('%-12s %8s %8s %8s %8s\n', 'Date', 'High', 'Medium', 'Low', 'Total');
    fprintf('%s\n', repmat('-', 1, 52));

    for d = 1:length(dailyResults)
        day = dailyResults{d};
        highStr = sprintf('%d-%d', day.High(1), day.High(2));
        medStr = sprintf('%d-%d', day.Medium(1), day.Medium(2));
        lowStr = sprintf('%d-%d', day.Low(1), day.Low(2));
        totalW = day.High(1) + day.Medium(1) + day.Low(1);
        totalL = day.High(2) + day.Medium(2) + day.Low(2);
        totalStr = sprintf('%d-%d', totalW, totalL);

        fprintf('%-12s %8s %8s %8s %8s\n', day.date, highStr, medStr, lowStr, totalStr);
    end

    % Print detailed bet log
    fprintf('\n============================================\n');
    fprintf('           DETAILED BET LOG\n');
    fprintf('============================================\n\n');

    for c = 1:length(confLevels)
        conf = confLevels{c};
        bets = results.(conf).bets;

        if isempty(bets)
            continue;
        end

        fprintf('--- %s Confidence Bets ---\n\n', conf);

        for b = 1:length(bets)
            bet = bets{b};
            if bet.push
                resultStr = 'PUSH';
            elseif bet.covered
                resultStr = 'WIN';
            else
                resultStr = 'LOSS';
            end

            fprintf('%s: %s @ %s (%d-%d)\n', bet.date, ...
                getShortName(bet.away), getShortName(bet.home), ...
                bet.awayScore, bet.homeScore);
            fprintf('  Bet: %s -> %s\n\n', bet.bet, resultStr);
        end
    end

    fprintf('============================================\n');
    fprintf('           BACKTEST COMPLETE\n');
    fprintf('============================================\n');
end

function scores = fetchScoresForDate(espnDate)
    % Fetch scores from ESPN API for a specific date
    scores = {};

    try
        url = sprintf('https://site.api.espn.com/apis/site/v2/sports/basketball/mens-college-basketball/scoreboard?dates=%s&limit=500&groups=50', espnDate);
        options = weboptions('Timeout', 30, 'ContentType', 'json');
        data = webread(url, options);

        if ~isfield(data, 'events') || isempty(data.events)
            return;
        end

        for i = 1:length(data.events)
            event = data.events(i);

            % Check if game is final
            if ~isfield(event, 'status')
                continue;
            end
            statusName = '';
            if isfield(event.status, 'type') && isfield(event.status.type, 'name')
                statusName = event.status.type.name;
            end
            % Accept both STATUS_FINAL and just FINAL
            if ~contains(lower(statusName), 'final')
                continue;
            end

            if ~isfield(event, 'competitions') || isempty(event.competitions)
                continue;
            end

            comp = event.competitions(1);
            if ~isfield(comp, 'competitors') || length(comp.competitors) < 2
                continue;
            end

            game = struct('homeTeam', '', 'awayTeam', '', 'homeScore', 0, 'awayScore', 0);

            for j = 1:length(comp.competitors)
                team = comp.competitors(j);
                teamName = team.team.displayName;
                teamScore = str2double(team.score);

                if strcmp(team.homeAway, 'home')
                    game.homeTeam = teamName;
                    game.homeScore = teamScore;
                else
                    game.awayTeam = teamName;
                    game.awayScore = teamScore;
                end
            end

            scores{end+1} = game;
        end
    catch ME
        fprintf('    ESPN API error: %s\n', ME.message);
    end
end

function [awayScore, homeScore, found] = findGameScore(scores, awayTeam, homeTeam)
    % Find a game in the scores list
    awayScore = 0;
    homeScore = 0;
    found = false;

    awayShort = lower(getShortName(awayTeam));
    homeShort = lower(getShortName(homeTeam));

    for i = 1:length(scores)
        game = scores{i};

        gameAway = lower(game.awayTeam);
        gameHome = lower(game.homeTeam);

        % Try multiple matching strategies
        awayMatch = contains(gameAway, awayShort) || contains(awayShort, strtok(gameAway));
        homeMatch = contains(gameHome, homeShort) || contains(homeShort, strtok(gameHome));

        % Also try matching just the first word of each
        if ~awayMatch
            awayMatch = strcmp(strtok(gameAway), strtok(awayShort));
        end
        if ~homeMatch
            homeMatch = strcmp(strtok(gameHome), strtok(homeShort));
        end

        if awayMatch && homeMatch
            awayScore = game.awayScore;
            homeScore = game.homeScore;
            found = true;
            return;
        end
    end

    % Debug: print what we were looking for and what ESPN has
    fprintf('      Looking for: "%s" @ "%s"\n', awayShort, homeShort);
    fprintf('      ESPN games available:\n');
    for i = 1:length(scores)
        game = scores{i};
        fprintf('        %s @ %s\n', game.awayTeam, game.homeTeam);
    end
end

function match = containsTeamName(betTeam, fullTeam)
    % Check if betTeam matches fullTeam
    betTeam = lower(betTeam);
    fullTeam = lower(fullTeam);

    match = contains(fullTeam, betTeam) || contains(betTeam, getShortName(fullTeam));
end

function shortName = getShortName(fullName)
    % Get short team name
    fullName = char(fullName);

    % Remove common suffixes
    shortName = regexprep(fullName, '\s+(Wildcats|Badgers|Wolverines|Bulldogs|Tigers|Bears|Cougars|Eagles|Hawks|Cardinals|Cavaliers|Hokies|Blue Devils|Orange|Panthers|Hurricanes|Boilermakers|Hoosiers|Hawkeyes|Spartans|Buckeyes|Bruins|Trojans|Ducks|Huskies|Razorbacks|Rebels|Crimson Tide|Volunteers|Gators|Jayhawks|Cyclones|Cowboys|Sooners|Longhorns|Aggies|Red Raiders|Horned Frogs|Mountaineers|Golden Eagles|Musketeers|Hoyas|Friars|Pirates|Red Storm|Bluejays|Utes|Buffaloes|Sun Devils|Beavers|Cardinal|Golden Bears|Demon Deacons|Tar Heels|Fighting Irish|Yellow Jackets|Seminoles|Terrapins|Scarlet Knights|Nittany Lions|Golden Gophers|Cornhuskers|Knights|Gamecocks|Commodores|Blue Demons|Gaels|Redhawks)$', '', 'ignorecase');

    shortName = strtrim(shortName);

    % Handle special cases
    if contains(lower(shortName), 'florida st')
        shortName = 'Florida St';
    elseif contains(lower(shortName), 'michigan st')
        shortName = 'Michigan St';
    elseif contains(lower(shortName), 'ohio st')
        shortName = 'Ohio St';
    elseif contains(lower(shortName), 'penn st')
        shortName = 'Penn St';
    elseif contains(lower(shortName), 'oklahoma st')
        shortName = 'Oklahoma St';
    elseif contains(lower(shortName), 'iowa st')
        shortName = 'Iowa St';
    elseif contains(lower(shortName), 'kansas st')
        shortName = 'Kansas St';
    elseif contains(lower(shortName), 'mississippi st')
        shortName = 'Mississippi St';
    elseif contains(lower(shortName), 'arizona st')
        shortName = 'Arizona St';
    end
end
