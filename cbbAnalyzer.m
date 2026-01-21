function cbbAnalyzer()
% CBBANALYZER - College Basketball Betting Analyzer with KenPom-style metrics
%
% Fetches efficiency data for Power 5 teams and compares predictions
% against betting lines to identify value bets.
%
% Usage: cbbAnalyzer()

    fprintf('\n============================================\n');
    fprintf('   COLLEGE BASKETBALL BETTING ANALYZER\n');
    fprintf('============================================\n\n');

    % Step 0: Check yesterday's results first
    %checkYesterdayResults();

    % Step 1: Load/fetch KenPom-style efficiency data
    fprintf('Loading team efficiency data...\n');
    teamData = fetchEfficiencyData();

    if isempty(teamData)
        error('Could not load team efficiency data.');
    end

    fprintf('Loaded data for %d teams\n\n', length(teamData));

    % Step 2: Fetch betting lines (try today, then next days up to 10 days out)
    fprintf('Fetching betting lines...\n');
    selectedDate = datetime('now', 'TimeZone', 'America/New_York');
    games = {};
    checkDate = selectedDate;
    power5Games = {};

    for dayOffset = 0:10
        checkDate = selectedDate + days(dayOffset);
        games = fetchCBBOdds(checkDate);

        if ~isempty(games)
            % Check if any games have Power 5 teams
            power5Games = filterPower5Games(games, teamData);

            if ~isempty(power5Games)
                if dayOffset == 0
                    fprintf('Found %d Power 5 games for today (%d total)\n\n', length(power5Games), length(games));
                else
                    fprintf('Found %d Power 5 games for %s (%d total)\n\n', length(power5Games), datestr(checkDate, 'mm/dd/yy'), length(games));
                end
                break;
            end
        end
    end

    if isempty(power5Games)
        fprintf('No Power 5 games with betting lines available.\n');
        fprintf('(Odds typically posted 1-2 days before games. Try again later.)\n');
        return;
    end

    games = power5Games;

    % Step 3: Analyze each game
    fprintf('============================================\n');
    fprintf('     GAME ANALYSIS - %s\n', datestr(checkDate, 'mm/dd/yy'));
    fprintf('============================================\n');

    valueBets = {};

    % Create CSV file for output (with date in filename)
    csvFilename = sprintf('BetResults(%s).csv', datestr(checkDate, 'mm-dd-yy'));
    csvFile = fullfile(fileparts(mfilename('fullpath')), csvFilename);
    fid = fopen(csvFile, 'w');
    if fid == -1
        warning('Could not create CSV file.');
    else
        % Write header with enhanced metrics
        fprintf(fid, 'Date,Time,AwayTeam,HomeTeam,');
        fprintf(fid, 'PredictedScore,');
        fprintf(fid, 'AwayAdjO,AwayAdjD,AwayRank,AwaySOS,AwayLuck,AwayLast10,');
        fprintf(fid, 'HomeAdjO,HomeAdjD,HomeRank,HomeSOS,HomeLuck,HomeLast10,');
        fprintf(fid, 'HomeCourtAdj,RoadAdj,');
        fprintf(fid, 'PredictedAway,PredictedHome,PredictedSpread,PredictedTotal,');
        fprintf(fid, 'BettingSpread,BettingTotal,SpreadEdge,TotalEdge,');
        fprintf(fid, 'HasValue,Recommendation,Confidence\n');
    end

    for i = 1:length(games)
        game = games{i};
        analysis = analyzeGame(game, teamData);

        if ~isempty(analysis)
            % Write to CSV
            if fid ~= -1
                % Parse game time
                try
                    gameTime = datetime(analysis.startTime, 'InputFormat', 'yyyy-MM-dd''T''HH:mm:ss''Z''', 'TimeZone', 'UTC');
                    gameTime.TimeZone = 'America/New_York';
                    dateStr = datestr(gameTime, 'yyyy-mm-dd');
                    timeStr = datestr(gameTime, 'HH:MM');
                catch
                    dateStr = datestr(now, 'yyyy-mm-dd');
                    timeStr = 'TBD';
                end

                % Escape team names (remove commas)
                awayName = strrep(analysis.awayTeam, ',', '');
                homeName = strrep(analysis.homeTeam, ',', '');
                recStr = strrep(analysis.recommendation, ',', ';');

                % Format predicted score as "Away-Home" (rounded to integers)
                predictedScoreStr = sprintf('%d-%d', round(analysis.predictedAway), round(analysis.predictedHome));

                % Write row with all metrics
                fprintf(fid, '%s,%s,%s,%s,', dateStr, timeStr, awayName, homeName);
                fprintf(fid, '%s,', predictedScoreStr);
                fprintf(fid, '%.1f,%.1f,%d,%.1f,%.1f,%.1f,', ...
                    analysis.awayAdjO, analysis.awayAdjD, analysis.awayRank, ...
                    analysis.awaySOS, analysis.awayLuck, analysis.awayLast10);
                fprintf(fid, '%.1f,%.1f,%d,%.1f,%.1f,%.1f,', ...
                    analysis.homeAdjO, analysis.homeAdjD, analysis.homeRank, ...
                    analysis.homeSOS, analysis.homeLuck, analysis.homeLast10);
                fprintf(fid, '%.1f,%.1f,', analysis.homeCourtAdj, analysis.roadAdj);
                fprintf(fid, '%.1f,%.1f,%.1f,%.1f,', ...
                    analysis.predictedAway, analysis.predictedHome, ...
                    analysis.predictedSpread, analysis.predictedTotal);
                fprintf(fid, '%.1f,%.1f,%.1f,%.1f,', ...
                    analysis.bettingSpread, analysis.bettingTotal, ...
                    analysis.spreadEdge, analysis.totalEdge);
                fprintf(fid, '%d,"%s",%s\n', analysis.hasValue, recStr, analysis.confidence);
            end

            displayAnalysis(analysis);

            % Track value bets
            if analysis.hasValue
                valueBets{end+1} = analysis; %#ok<AGROW>
            end
        end
    end

    % Close CSV file
    if fid ~= -1
        fclose(fid);
        fprintf('\nData exported to: %s\n', csvFile);
    end

    % Log predictions for tracking
    logPredictions(valueBets);

    % Step 4: Summary of value bets
    fprintf('\n============================================\n');
    fprintf('           VALUE BETS SUMMARY\n');
    fprintf('============================================\n');

    if isempty(valueBets)
        fprintf('No significant value bets identified today.\n');
    else
        fprintf('Found %d potential value bets:\n\n', length(valueBets));
        for i = 1:length(valueBets)
            vb = valueBets{i};
            fprintf('%d. %s @ %s\n', i, vb.awayTeam, vb.homeTeam);
            fprintf('   Predicted: %s %.1f - %s %.1f\n', vb.awayTeam, vb.predictedAway, vb.homeTeam, vb.predictedHome);
            fprintf('   Bet: %s\n', vb.recommendation);
            fprintf('   Edge: %.1f points\n', vb.edge);
            fprintf('   Confidence: %s\n\n', vb.confidence);
        end
    end
end

function teamData = fetchEfficiencyData()
    % Fetch efficiency data - CSV is source of truth

    cacheFile = fullfile(fileparts(mfilename('fullpath')), 'cbb_efficiency_cache.mat');
    csvFile = fullfile(fileparts(mfilename('fullpath')), 'cbb_efficiency_data.csv');

    % ALWAYS prefer CSV file as source of truth (contains HCA data from Bart Torvik)
    if isfile(csvFile)
        csvInfo = dir(csvFile);
        cacheValid = false;

        % Only use cache if it's newer than CSV
        if isfile(cacheFile)
            cached = load(cacheFile);
            cacheInfo = dir(cacheFile);
            if cacheInfo.datenum > csvInfo.datenum && isfield(cached, 'teamData')
                % Check if cache has HCA data
                if ~isempty(cached.teamData) && isfield(cached.teamData, 'homeAdj') && cached.teamData(1).homeAdj ~= 3.5
                    cacheValid = true;
                    teamData = cached.teamData;
                    fprintf('Using cached data with HCA.\n');
                    return;
                end
            end
        end

        % Load from CSV (has HCA data)
        fprintf('Loading data from CSV file...\n');
        teamData = loadFromCSV(csvFile);
        if ~isempty(teamData)
            timestamp = now; %#ok<NASGU>
            save(cacheFile, 'teamData', 'timestamp');
            fprintf('Loaded %d teams from CSV (with HCA data).\n', length(teamData));
            return;
        end
    end

    % Fallback: Try to scrape from Bart Torvik
    fprintf('No CSV found. Trying Bart Torvik...\n');

    try
        teamData = scrapeBartTorvik();
        if ~isempty(teamData)
            timestamp = now; %#ok<NASGU>
            save(cacheFile, 'teamData', 'timestamp');
            fprintf('Data cached successfully.\n');
            return;
        end
    catch ME
        fprintf('Bart Torvik scrape failed: %s\n', ME.message);
    end

    % No data available - show instructions
    fprintf('\n');
    fprintf('=======================================================\n');
    fprintf('  COULD NOT FETCH LIVE DATA\n');
    fprintf('=======================================================\n');
    fprintf('\n');
    fprintf('Bart Torvik has bot protection that blocks MATLAB.\n');
    fprintf('\n');
    fprintf('To fix this, create a CSV file at:\n');
    fprintf('  %s\n', csvFile);
    fprintf('\n');
    fprintf('With columns: Team,Conf,AdjO,AdjD,AdjT,Record,Rank\n');
    fprintf('\n');
    fprintf('You can export data from:\n');
    fprintf('  - barttorvik.com (copy table to Excel, save as CSV)\n');
    fprintf('  - kenpom.com (if you have subscription)\n');
    fprintf('\n');
    error('No efficiency data available. See instructions above.');
end

function teamData = loadFromCSV(csvFile)
    % Load efficiency data from CSV file

    teamData = struct('name', {}, 'adjO', {}, 'adjD', {}, 'adjT', {}, ...
                      'conference', {}, 'sos', {}, 'homeAdj', {}, 'awayAdj', {}, ...
                      'luck', {}, 'last10Net', {}, 'record', {}, 'rank', {}, ...
                      'barthag', {}, 'wab', {}, 'adjOrank', {}, 'adjDrank', {}, ...
                      'homeRecord', {}, 'awayRecord', {}, 'confRecord', {}, ...
                      'q1Record', {}, 'q2Record', {}, 'q3Record', {}, 'q4Record', {});

    try
        data = readtable(csvFile, 'TextType', 'string');

        % Power 5 conferences + WCC
        power5 = {'SEC', 'B10', 'B12', 'ACC', 'BE', 'WCC'};

        for i = 1:height(data)
            % Get conference - try different column names
            if ismember('Conf', data.Properties.VariableNames)
                conf = char(data.Conf(i));
            elseif ismember('Conference', data.Properties.VariableNames)
                conf = char(data.Conference(i));
            else
                continue;
            end

            % Only keep Power 5 teams
            if ~any(strcmp(conf, power5))
                continue;
            end

            idx = length(teamData) + 1;

            % Team name
            if ismember('Team', data.Properties.VariableNames)
                teamData(idx).name = char(data.Team(i));
            elseif ismember('TeamName', data.Properties.VariableNames)
                teamData(idx).name = char(data.TeamName(i));
            end

            teamData(idx).conference = conf;

            % Core stats
            if ismember('AdjO', data.Properties.VariableNames)
                teamData(idx).adjO = data.AdjO(i);
            elseif ismember('AdjOE', data.Properties.VariableNames)
                teamData(idx).adjO = data.AdjOE(i);
            end

            if ismember('AdjD', data.Properties.VariableNames)
                teamData(idx).adjD = data.AdjD(i);
            elseif ismember('AdjDE', data.Properties.VariableNames)
                teamData(idx).adjD = data.AdjDE(i);
            end

            if ismember('AdjT', data.Properties.VariableNames)
                teamData(idx).adjT = data.AdjT(i);
            else
                teamData(idx).adjT = 68;
            end

            if ismember('Record', data.Properties.VariableNames)
                teamData(idx).record = char(data.Record(i));
            else
                teamData(idx).record = 'N/A';
            end

            if ismember('Rank', data.Properties.VariableNames)
                teamData(idx).rank = data.Rank(i);
            else
                teamData(idx).rank = i;
            end

            % Optional stats
            if ismember('Barthag', data.Properties.VariableNames)
                teamData(idx).barthag = data.Barthag(i);
            else
                teamData(idx).barthag = 0;
            end

            if ismember('WAB', data.Properties.VariableNames)
                teamData(idx).wab = data.WAB(i);
            else
                teamData(idx).wab = 0;
            end

            if ismember('SOS', data.Properties.VariableNames)
                teamData(idx).sos = data.SOS(i);
            else
                teamData(idx).sos = 0;
            end

            if ismember('Luck', data.Properties.VariableNames)
                teamData(idx).luck = data.Luck(i);
            else
                teamData(idx).luck = 0;
            end

            % Home Court Advantage from Bart Torvik
            if ismember('HCA', data.Properties.VariableNames)
                teamData(idx).homeAdj = data.HCA(i);
                teamData(idx).awayAdj = -data.HCA(i);
            else
                teamData(idx).homeAdj = 3.5;  % Default if no HCA data
                teamData(idx).awayAdj = -3.5;
            end
            teamData(idx).last10Net = -teamData(idx).luck * 0.5;
            teamData(idx).adjOrank = 0;
            teamData(idx).adjDrank = 0;
            teamData(idx).homeRecord = '';
            teamData(idx).awayRecord = '';
            teamData(idx).confRecord = '';
            teamData(idx).q1Record = '';
            teamData(idx).q2Record = '';
            teamData(idx).q3Record = '';
            teamData(idx).q4Record = '';
        end
    catch ME
        fprintf('Error reading CSV: %s\n', ME.message);
        teamData = [];
    end
end

function teamData = scrapeBartTorvik()
    % Fetch stats from Sports Reference (more accessible)

    % Get current season year
    currentMonth = month(datetime('now'));
    if currentMonth >= 10
        season = year(datetime('now')) + 1;
    else
        season = year(datetime('now'));
    end

    fprintf('  Fetching %d season data from Sports Reference...\n', season);

    % Sports Reference ratings page
    url = sprintf('https://www.sports-reference.com/cbb/seasons/men/%d-ratings.html', season);

    options = weboptions('Timeout', 60, 'ContentType', 'text', ...
        'UserAgent', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36');

    try
        html = webread(url, options);
    catch ME
        error('Failed to fetch data: %s', ME.message);
    end

    % Initialize struct
    teamData = struct('name', {}, 'adjO', {}, 'adjD', {}, 'adjT', {}, ...
                      'conference', {}, 'sos', {}, 'homeAdj', {}, 'awayAdj', {}, ...
                      'luck', {}, 'last10Net', {}, 'record', {}, 'rank', {}, ...
                      'barthag', {}, 'wab', {}, 'adjOrank', {}, 'adjDrank', {}, ...
                      'homeRecord', {}, 'awayRecord', {}, 'confRecord', {}, ...
                      'q1Record', {}, 'q2Record', {}, 'q3Record', {}, 'q4Record', {});

    % Power 5 conferences (Sports Ref uses full names)
    power5Map = containers.Map(...
        {'SEC', 'Big Ten', 'Big 12', 'ACC', 'Big East'}, ...
        {'SEC', 'B10', 'B12', 'ACC', 'BE'});

    fprintf('  Parsing ratings table...\n');

    % Find the ratings table - look for table with id="ratings"
    tablePattern = '<table[^>]*id="ratings"[^>]*>(.*?)</table>';
    tableMatch = regexp(html, tablePattern, 'tokens', 'once');

    if isempty(tableMatch)
        % Try alternate pattern
        tablePattern = '<table[^>]*class="[^"]*sortable[^"]*"[^>]*>(.*?)</table>';
        tableMatch = regexp(html, tablePattern, 'tokens', 'once');
    end

    if isempty(tableMatch)
        error('Could not find ratings table in HTML.');
    end

    tableHtml = tableMatch{1};

    % Extract rows
    rowPattern = '<tr[^>]*>(.*?)</tr>';
    rows = regexp(tableHtml, rowPattern, 'tokens');

    rankNum = 0;
    for i = 1:length(rows)
        rowHtml = rows{i}{1};

        % Skip header rows
        if contains(rowHtml, '<th')
            continue;
        end

        % Extract cells
        cellPattern = '<td[^>]*>(.*?)</td>';
        cells = regexp(rowHtml, cellPattern, 'tokens');

        if length(cells) < 8
            continue;
        end

        try
            % Parse team name (usually in cell 2 with a link)
            teamCell = cells{2}{1};
            teamName = regexprep(teamCell, '<[^>]*>', '');
            teamName = strtrim(teamName);

            if isempty(teamName)
                continue;
            end

            % Parse conference (cell 3)
            confCell = cells{3}{1};
            conf = regexprep(confCell, '<[^>]*>', '');
            conf = strtrim(conf);

            % Only keep Power 5 teams
            if ~isKey(power5Map, conf)
                continue;
            end

            rankNum = rankNum + 1;
            idx = length(teamData) + 1;

            teamData(idx).rank = rankNum;
            teamData(idx).name = teamName;
            teamData(idx).conference = power5Map(conf);

            % Record (cell 5: W-L)
            winsCell = regexprep(cells{5}{1}, '<[^>]*>', '');
            lossCell = regexprep(cells{6}{1}, '<[^>]*>', '');
            teamData(idx).record = sprintf('%s-%s', strtrim(winsCell), strtrim(lossCell));

            % SOS (cell 8)
            sosCell = regexprep(cells{8}{1}, '<[^>]*>', '');
            teamData(idx).sos = str2double(strtrim(sosCell));

            % Offensive Rating (ORtg) - typically around cell 10-12
            % Defensive Rating (DRtg) - typically around cell 11-13
            % These are per-100-possession ratings

            if length(cells) >= 12
                ortgCell = regexprep(cells{11}{1}, '<[^>]*>', '');
                drtgCell = regexprep(cells{12}{1}, '<[^>]*>', '');
                teamData(idx).adjO = str2double(strtrim(ortgCell));
                teamData(idx).adjD = str2double(strtrim(drtgCell));
            else
                teamData(idx).adjO = 100;
                teamData(idx).adjD = 100;
            end

            % Default tempo
            teamData(idx).adjT = 68;

            % Calculate barthag from ratings
            if ~isnan(teamData(idx).adjO) && ~isnan(teamData(idx).adjD)
                netRtg = teamData(idx).adjO - teamData(idx).adjD;
                teamData(idx).barthag = 0.5 + netRtg / 40;  % Rough conversion
            else
                teamData(idx).barthag = 0.5;
            end

            % Defaults for missing fields
            teamData(idx).wab = 0;
            teamData(idx).luck = 0;
            teamData(idx).homeAdj = 3.5;
            teamData(idx).awayAdj = -3.5;
            teamData(idx).last10Net = 0;
            teamData(idx).adjOrank = 0;
            teamData(idx).adjDrank = 0;
            teamData(idx).homeRecord = '';
            teamData(idx).awayRecord = '';
            teamData(idx).confRecord = '';
            teamData(idx).q1Record = '';
            teamData(idx).q2Record = '';
            teamData(idx).q3Record = '';
            teamData(idx).q4Record = '';

        catch
            continue;
        end
    end

    fprintf('  Found %d Power 5 teams\n', length(teamData));

    if isempty(teamData)
        error('Could not parse team data from Sports Reference.');
    end
end

function games = fetchCBBOdds(targetDate)
    % Fetch college basketball odds from The Odds API for a specific date

    % Read API key from file
    keyFile = fullfile(fileparts(mfilename('fullpath')), 'odds_api_key.txt');
    if isfile(keyFile)
        apiKey = strtrim(fileread(keyFile));
    else
        error('No API key found. Create odds_api_key.txt with your key.');
    end

    baseUrl = 'https://api.the-odds-api.com/v4/sports/';
    sport = 'basketball_ncaab';

    url = sprintf('%s%s/odds/?apiKey=%s&regions=us&markets=h2h,spreads,totals&oddsFormat=american', ...
        baseUrl, sport, apiKey);

    options = weboptions('Timeout', 30, 'ContentType', 'json');

    try
        data = webread(url, options);
    catch ME
        fprintf('Error fetching odds: %s\n', ME.message);
        games = {};
        return;
    end

    if isempty(data)
        games = {};
        return;
    end

    % Parse games for the selected date
    games = {};


    % Set target date boundaries (start and end of day in ET)
    targetStart = targetDate;
    targetStart.Hour = 0;
    targetStart.Minute = 0;
    targetStart.Second = 0;
    targetEnd = targetStart + days(1);

    for i = 1:length(data)
        game = data(i);

        % Check if game is on the selected date
        try
            gameDateTime = datetime(game.commence_time, 'InputFormat', 'yyyy-MM-dd''T''HH:mm:ss''Z''', 'TimeZone', 'UTC');
            gameDateTime.TimeZone = 'America/New_York';

            if gameDateTime < targetStart || gameDateTime >= targetEnd
                continue;
            end
        catch
            continue;
        end

        gameInfo = struct();
        gameInfo.id = game.id;
        gameInfo.homeTeam = game.home_team;
        gameInfo.awayTeam = game.away_team;
        gameInfo.startTime = game.commence_time;
        gameInfo.bookmakers = game.bookmakers;

        games{end+1} = gameInfo; %#ok<AGROW>
    end
end

function power5Games = filterPower5Games(games, teamData)
    % Filter games to only include those with both teams in Power 5

    power5Games = {};

    for i = 1:length(games)
        game = games{i};

        homeIdx = findTeam(game.homeTeam, teamData);
        awayIdx = findTeam(game.awayTeam, teamData);

        if ~isempty(homeIdx) && ~isempty(awayIdx)
            power5Games{end+1} = game; %#ok<AGROW>
        end
    end
end

function analysis = analyzeGame(game, teamData)
    % Analyze a single game using efficiency data

    analysis = [];

    % Find teams in our database
    homeIdx = findTeam(game.homeTeam, teamData);
    awayIdx = findTeam(game.awayTeam, teamData);

    if isempty(homeIdx) || isempty(awayIdx)
        % One or both teams not in Power 5 database
        return;
    end

    homeTeam = teamData(homeIdx);
    awayTeam = teamData(awayIdx);

    % Get betting lines
    [spread, total, homeML, awayML] = extractOdds(game.bookmakers, game.homeTeam);

    if isempty(spread)
        return;
    end

    % ===========================================
    % ADVANCED PREDICTION MODEL v2.0
    % Factors: SOS, Quadrant Performance, Recency, Momentum,
    %          Home/Away Splits, Luck Regression, Conference Adjustment
    % ===========================================

    nationalAvg = 100.0;

    % --- 1. BASE EFFICIENCY CALCULATION ---
    expectedTempo = (homeTeam.adjT + awayTeam.adjT) / 2;

    % Base points using tempo-free formula
    homePts = (homeTeam.adjO * awayTeam.adjD / nationalAvg) * expectedTempo / 100;
    awayPts = (awayTeam.adjO * homeTeam.adjD / nationalAvg) * expectedTempo / 100;

    % --- 2. HOME COURT ADVANTAGE ---
    % Using flat 3.5 HCA for all teams
    % (Team-specific HCA data still fetched and stored in homeAdj field)
    %
    % COMMENTED OUT: Team-specific HCA calculation
    % if isfield(homeTeam, 'homeAdj') && homeTeam.homeAdj ~= 3.5 && homeTeam.homeAdj ~= 0
    %     scaledHCA = homeTeam.homeAdj * expectedTempo / 100;
    %     homePts = homePts + scaledHCA / 2;
    %     awayPts = awayPts - scaledHCA / 2;
    %     actualHCA = scaledHCA;
    % else
    %     scaledHCA = 3.5;
    %     homePts = homePts + 1.75;
    %     awayPts = awayPts - 1.75;
    %     actualHCA = 3.5;
    % end
    %
    % Flat 3.5 HCA for all teams
    actualHCA = 3.5;
    homePts = homePts + 1.75;
    awayPts = awayPts - 1.75;

    % --- 3. QUADRANT-WEIGHTED SOS ADJUSTMENT ---
    % Teams with good Q1/Q2 records perform better vs quality opponents
    homeQ1Q2bonus = 0;
    awayQ1Q2bonus = 0;

    if isfield(homeTeam, 'q1Record') && ~isempty(homeTeam.q1Record)
        [q1w, q1l] = parseRecordLocal(homeTeam.q1Record);
        [q2w, q2l] = parseRecordLocal(homeTeam.q2Record);
        totalQ1Q2 = q1w + q1l + q2w + q2l;
        if totalQ1Q2 >= 3
            q1q2WinPct = (q1w + q2w) / totalQ1Q2;
            % Teams that win Q1/Q2 games get a boost (0 to +2 pts)
            homeQ1Q2bonus = (q1q2WinPct - 0.4) * 5;  % .400 is baseline
            homeQ1Q2bonus = max(-1.5, min(2, homeQ1Q2bonus));
        end
    end

    if isfield(awayTeam, 'q1Record') && ~isempty(awayTeam.q1Record)
        [q1w, q1l] = parseRecordLocal(awayTeam.q1Record);
        [q2w, q2l] = parseRecordLocal(awayTeam.q2Record);
        totalQ1Q2 = q1w + q1l + q2w + q2l;
        if totalQ1Q2 >= 3
            q1q2WinPct = (q1w + q2w) / totalQ1Q2;
            awayQ1Q2bonus = (q1q2WinPct - 0.4) * 5;
            awayQ1Q2bonus = max(-1.5, min(2, awayQ1Q2bonus));
        end
    end

    % Apply Q1/Q2 bonus - matters more when playing ranked opponent
    if homeTeam.rank <= 50
        awayPts = awayPts + awayQ1Q2bonus * 0.8;  % Away team's Q1Q2 matters vs ranked home
    end
    if awayTeam.rank <= 50
        homePts = homePts + homeQ1Q2bonus * 0.8;  % Home team's Q1Q2 matters vs ranked away
    end

    % --- 4. STRENGTH OF SCHEDULE ADJUSTMENT ---
    if isfield(homeTeam, 'sos') && isfield(awayTeam, 'sos') && homeTeam.sos > 0 && awayTeam.sos > 0
        % Compare SOS between teams - tougher schedule = more battle-tested
        sosDiff = homeTeam.sos - awayTeam.sos;
        % Team with tougher SOS gets slight boost (0.4 pts per 0.1 SOS diff)
        sosAdjustment = sosDiff * 4;
        sosAdjustment = max(-2, min(2, sosAdjustment));  % Cap at +/- 2 pts
        homePts = homePts + sosAdjustment / 2;
        awayPts = awayPts - sosAdjustment / 2;
    end

    % --- 5. LUCK REGRESSION ---
    if isfield(homeTeam, 'luck') && isfield(awayTeam, 'luck')
        luckWeight = 0.6;  % Regress 60% of luck rating
        homePts = homePts - (homeTeam.luck * luckWeight);
        awayPts = awayPts - (awayTeam.luck * luckWeight);
    end

    % --- 6. RECENCY-WEIGHTED FORM ---
    % Recent games (last 10) weighted 2x more than season average
    if isfield(homeTeam, 'last10Net') && isfield(awayTeam, 'last10Net')
        recencyWeight = 0.6;  % Strong weight on recent form
        homePts = homePts + (homeTeam.last10Net * recencyWeight);
        awayPts = awayPts + (awayTeam.last10Net * recencyWeight);
    end

    % --- 7. MOMENTUM/STREAK FACTOR ---
    % Calculate momentum from last10Net, luck, and rank
    homeStreak = 0;
    awayStreak = 0;

    % Home team momentum from last10Net (hot/cold streak)
    if isfield(homeTeam, 'last10Net')
        homeStreak = homeStreak + homeTeam.last10Net * 0.5;
    end

    % Home team rank bonus/penalty
    if isfield(homeTeam, 'rank') && ~isnan(homeTeam.rank)
        if homeTeam.rank <= 10
            homeStreak = homeStreak + 0.6;  % Elite team
        elseif homeTeam.rank <= 25
            homeStreak = homeStreak + 0.3;  % Ranked team
        elseif homeTeam.rank > 60
            homeStreak = homeStreak - 0.3;  % Bottom tier
        end
    end

    % Home team luck regression
    if isfield(homeTeam, 'luck') && ~isnan(homeTeam.luck)
        homeStreak = homeStreak - homeTeam.luck * 0.2;
    end

    % Away team momentum from last10Net
    if isfield(awayTeam, 'last10Net')
        awayStreak = awayStreak + awayTeam.last10Net * 0.5;
    end

    % Away team rank bonus/penalty
    if isfield(awayTeam, 'rank') && ~isnan(awayTeam.rank)
        if awayTeam.rank <= 10
            awayStreak = awayStreak + 0.6;
        elseif awayTeam.rank <= 25
            awayStreak = awayStreak + 0.3;
        elseif awayTeam.rank > 60
            awayStreak = awayStreak - 0.3;
        end
    end

    % Away team luck regression
    if isfield(awayTeam, 'luck') && ~isnan(awayTeam.luck)
        awayStreak = awayStreak - awayTeam.luck * 0.2;
    end

    homePts = homePts + homeStreak;
    awayPts = awayPts + awayStreak;

    % --- 8. CONFERENCE PLAY ADJUSTMENT ---
    % REMOVED: Was adding arbitrary conference strength bonuses (SEC +1.5, B10 +1.2, etc.)
    % Now relying solely on SOS (Strength of Schedule) from section 4 to capture
    % schedule difficulty - this is more data-driven than blanket conference bonuses

    % --- 9. MARGIN OF VICTORY / PYTHAGOREAN ADJUSTMENT ---
    % Teams with higher Barthag relative to record are undervalued
    if isfield(homeTeam, 'barthag') && isfield(awayTeam, 'barthag')
        if ~isnan(homeTeam.barthag) && ~isnan(awayTeam.barthag)
            % Barthag is expected win %, compare to calculate "true strength"
            barthagDiff = homeTeam.barthag - awayTeam.barthag;
            % Convert to point spread (rough: 0.1 barthag diff = 3 pts)
            pythagAdjust = barthagDiff * 30;
            pythagAdjust = max(-5, min(5, pythagAdjust));

            % Blend with efficiency prediction (25% weight to Pythag)
            currentSpread = awayPts - homePts;
            pythagSpread = -pythagAdjust;  % Negative = home favored

            blendedSpread = currentSpread * 0.75 + pythagSpread * 0.25;
            adjustment = blendedSpread - currentSpread;
            homePts = homePts - adjustment / 2;
            awayPts = awayPts + adjustment / 2;
        end
    end

    % --- 10. QUALITY WINS BONUS ---
    % Teams with more Q1 wins get additional credibility boost
    if isfield(homeTeam, 'q1Record') && ~isempty(homeTeam.q1Record)
        [q1w, ~] = parseRecordLocal(homeTeam.q1Record);
        if q1w >= 5
            homePts = homePts + 0.8;  % Elite Q1 resume
        elseif q1w >= 3
            homePts = homePts + 0.4;  % Good Q1 resume
        end
    end

    if isfield(awayTeam, 'q1Record') && ~isempty(awayTeam.q1Record)
        [q1w, ~] = parseRecordLocal(awayTeam.q1Record);
        if q1w >= 5
            awayPts = awayPts + 0.8;
        elseif q1w >= 3
            awayPts = awayPts + 0.4;
        end
    end

    % Predicted spread (negative means home favored)
    predictedSpread = awayPts - homePts;
    predictedTotal = homePts + awayPts;

    % Compare to betting lines
    spreadDiff = predictedSpread - spread;  % Positive = we like away team more
    totalDiff = predictedTotal - total;

    % Build analysis struct
    analysis = struct();
    analysis.homeTeam = game.homeTeam;
    analysis.awayTeam = game.awayTeam;
    analysis.startTime = game.startTime;

    % Basic efficiency stats
    analysis.homeAdjO = homeTeam.adjO;
    analysis.homeAdjD = homeTeam.adjD;
    analysis.homeRank = homeTeam.rank;
    analysis.awayAdjO = awayTeam.adjO;
    analysis.awayAdjD = awayTeam.adjD;
    analysis.awayRank = awayTeam.rank;

    % New enhanced metrics
    if isfield(homeTeam, 'sos')
        analysis.homeSOS = homeTeam.sos;
        analysis.awaySOS = awayTeam.sos;
    else
        analysis.homeSOS = 6.5;
        analysis.awaySOS = 6.5;
    end

    if isfield(homeTeam, 'luck')
        analysis.homeLuck = homeTeam.luck;
        analysis.awayLuck = awayTeam.luck;
    else
        analysis.homeLuck = 0;
        analysis.awayLuck = 0;
    end

    if isfield(homeTeam, 'last10Net')
        analysis.homeLast10 = homeTeam.last10Net;
        analysis.awayLast10 = awayTeam.last10Net;
    else
        analysis.homeLast10 = 0;
        analysis.awayLast10 = 0;
    end

    % Store the ACTUAL scaled HCA used in predictions (not raw value)
    analysis.homeCourtAdj = actualHCA;
    analysis.roadAdj = -actualHCA;

    % Quadrant records
    if isfield(homeTeam, 'q1Record')
        analysis.homeQ1 = homeTeam.q1Record;
        analysis.homeQ2 = homeTeam.q2Record;
    else
        analysis.homeQ1 = '';
        analysis.homeQ2 = '';
    end

    if isfield(awayTeam, 'q1Record')
        analysis.awayQ1 = awayTeam.q1Record;
        analysis.awayQ2 = awayTeam.q2Record;
    else
        analysis.awayQ1 = '';
        analysis.awayQ2 = '';
    end

    % Barthag (power rating)
    if isfield(homeTeam, 'barthag')
        analysis.homeBarthag = homeTeam.barthag;
        analysis.awayBarthag = awayTeam.barthag;
    else
        analysis.homeBarthag = 0;
        analysis.awayBarthag = 0;
    end

    % Momentum/streak indicators
    analysis.homeStreak = homeStreak;
    analysis.awayStreak = awayStreak;

    % Q1/Q2 bonus applied
    analysis.homeQ1Q2bonus = homeQ1Q2bonus;
    analysis.awayQ1Q2bonus = awayQ1Q2bonus;

    % Predictions
    analysis.predictedHome = homePts;
    analysis.predictedAway = awayPts;
    analysis.predictedSpread = predictedSpread;
    analysis.predictedTotal = predictedTotal;

    % Betting lines
    analysis.bettingSpread = spread;
    analysis.bettingTotal = total;
    analysis.homeML = homeML;
    analysis.awayML = awayML;

    % Edge calculations
    analysis.spreadEdge = spreadDiff;
    analysis.totalEdge = totalDiff;

    % Determine if there's value (>2 point edge)
    analysis.hasValue = false;
    analysis.recommendation = '';
    analysis.edge = 0;
    analysis.confidence = '';  % Empty unless there's a spread bet

    % Check spread edge - confidence is ONLY based on spread bets
    if abs(spreadDiff) >= 2
        analysis.hasValue = true;
        if spreadDiff > 0
            % Model likes away team more than line suggests - bet away team
            analysis.recommendation = sprintf('%s %+.1f', game.awayTeam, -spread);
            analysis.edge = spreadDiff;
        else
            % Model likes home team more than line suggests - bet home team
            analysis.recommendation = sprintf('%s %+.1f', game.homeTeam, spread);
            analysis.edge = abs(spreadDiff);
        end

        % Confidence based ONLY on spread edge
        if abs(spreadDiff) >= 4
            analysis.confidence = 'High';
        elseif abs(spreadDiff) >= 3
            analysis.confidence = 'Medium';
        else
            analysis.confidence = 'Low';
        end
    end

    % Check totals edge - does NOT affect confidence
    if abs(totalDiff) >= 3
        analysis.hasValue = true;
        if totalDiff > 0
            analysis.recommendation = [analysis.recommendation sprintf(' | OVER %.1f', total)];
        else
            analysis.recommendation = [analysis.recommendation sprintf(' | UNDER %.1f', total)];
        end
        if isempty(analysis.edge) || analysis.edge == 0
            analysis.edge = abs(totalDiff);
        end
    end
end

function [wins, losses] = parseRecordLocal(recordStr)
    % Parse "W-L" record string - local helper for analyzeGame
    wins = 0;
    losses = 0;
    if isempty(recordStr), return; end
    parts = strsplit(recordStr, '-');
    if length(parts) >= 2
        wins = str2double(parts{1});
        losses = str2double(parts{2});
        if isnan(wins), wins = 0; end
        if isnan(losses), losses = 0; end
    end
end

function idx = findTeam(teamName, teamData)
    % Find team in database using STRICT matching
    % Returns empty if no confident match found

    idx = [];

    % Normalize team name - remove common suffixes
    teamName = lower(strtrim(teamName));
    teamName = regexprep(teamName, '\s+(wildcats|badgers|wolverines|bulldogs|tigers|bears|cougars|eagles|hawks|cardinals|cavaliers|hokies|demon deacons|tar heels|blue devils|orange|panthers|yellow jackets|seminoles|hurricanes|fighting irish|red raiders|longhorns|aggies|sooners|cowboys|jayhawks|cyclones|horned frogs|mountaineers|golden eagles|musketeers|hoyas|friars|pirates|red storm|bluejays|creighton|boilermakers|hoosiers|hawkeyes|spartans|buckeyes|nittany lions|golden gophers|cornhuskers|terrapins|scarlet knights|bruins|trojans|ducks|huskies|beavers|sun devils|buffaloes|utes|razorbacks|rebels|crimson tide|volunteers|gators|gamecocks|commodores|colonels|mean green|owls|mustangs|blazers)$', '');
    teamName = strtrim(teamName);

    % Exclusion list - teams that should NOT match Power 5
    excludePatterns = {
        'eastern michigan', 'western michigan', 'central michigan', 'northern illinois', ...
        'ball state', 'kent state', 'bowling green', 'toledo', 'akron', 'ohio bobcats', ...
        'texas state', 'texas southern', 'texas a&m-cc', 'texas a&m-corpus', 'ut arlington', ...
        'utah state', 'utah valley', 'utah tech', 'southern utah', ...
        'arkansas state', 'arkansas-pine bluff', 'arkansas-little rock', 'ualr', ...
        'florida int''l', 'florida international', 'florida atlantic', 'fiu', 'fau', ...
        'florida gulf coast', 'fgcu', 'north florida', 'jacksonville', ...
        'tennessee state', 'tennessee tech', 'middle tennessee', 'east tennessee', ...
        'eastern illinois', 'western illinois', 'southern illinois', 'northern iowa', ...
        'eastern kentucky', 'western kentucky', 'northern kentucky', 'morehead', ...
        'northwestern state', 'southeast missouri', 'missouri state', ...
        'unc greensboro', 'unc wilmington', 'unc asheville', 'unc charlotte', ...
        'central arkansas', 'sam houston', 'stephen f. austin', 'lamar', ...
        'northern arizona', 'southern miss', 'louisiana tech', 'louisiana-monroe', ...
        'new mexico state', 'fresno state', 'san jose state', 'unlv', 'nevada'
    };

    % Check exclusions first
    for i = 1:numel(excludePatterns)
        if contains(teamName, excludePatterns{i})
            return;  % Return empty - not a Power 5 team
        end
    end

    % Exact name mappings (API name -> database name)
    % IMPORTANT: Include abbreviated forms (e.g., "florida st") to prevent
    % "Florida St" from incorrectly matching "Florida"
    nameMap = {
        'michigan state', 'michigan st.';
        'michigan st', 'michigan st.';
        'ohio state', 'ohio st.';
        'ohio st', 'ohio st.';
        'penn state', 'penn st.';
        'penn st', 'penn st.';
        'iowa state', 'iowa st.';
        'iowa st', 'iowa st.';
        'kansas state', 'kansas st.';
        'kansas st', 'kansas st.';
        'mississippi state', 'mississippi st.';
        'mississippi st', 'mississippi st.';
        'oklahoma state', 'oklahoma st.';
        'oklahoma st', 'oklahoma st.';
        'arizona state', 'arizona st.';
        'arizona st', 'arizona st.';
        'florida state', 'florida st.';
        'florida st', 'florida st.';
        'fsu', 'florida st.';
        'st. john''s', 'st. john''s';
        'saint john''s', 'st. john''s';
        'uconn', 'connecticut';
        'connecticut', 'connecticut';
        'lsu', 'lsu';
        'smu', 'smu';
        'ucf', 'ucf';
        'byu', 'byu';
        'tcu', 'tcu';
        'north carolina', 'north carolina';
        'nc state', 'nc state';
        'virginia tech', 'virginia tech';
        'wake forest', 'wake forest';
        'boston college', 'boston college';
        'georgia tech', 'georgia tech';
        'texas a&m', 'texas a&m';
        'ole miss', 'ole miss';
        'mississippi', 'ole miss';
        'washington state', 'washington st.';
        'washington st', 'washington st.';
        'oregon state', 'oregon st.';
        'oregon st', 'oregon st.';
        'saint mary''s', 'saint mary''s';
        'st. mary''s', 'saint mary''s';
        'gonzaga', 'gonzaga';
    };

    % Apply name mapping - check LONGER patterns first to avoid partial matches
    % Sort by length descending to match most specific first
    [~, sortIdx] = sort(cellfun(@length, nameMap(:,1)), 'descend');
    for i = sortIdx'
        if strcmp(teamName, nameMap{i, 1}) || startsWith(teamName, [nameMap{i, 1} ' '])
            teamName = nameMap{i, 2};
            break;
        end
    end

    % Search in database - find BEST match (longest database name that matches)
    % This prevents "Florida" from matching when "Florida St." is the correct team
    bestIdx = [];
    bestLen = 0;

    for i = 1:length(teamData)
        dbName = lower(teamData(i).name);

        % Exact match - return immediately
        if strcmp(teamName, dbName)
            idx = i;
            return;
        end

        % Team name starts with database name + space (e.g., "duke " matches "duke blue devils")
        if startsWith(teamName, [dbName ' '])
            if length(dbName) > bestLen
                bestIdx = i;
                bestLen = length(dbName);
            end
        end

        % Database name starts with team name + space (e.g., "michigan st." matches "michigan state")
        if startsWith(dbName, [teamName ' '])
            if length(dbName) > bestLen
                bestIdx = i;
                bestLen = length(dbName);
            end
        end
    end

    idx = bestIdx;
end

function [spread, total, homeML, awayML] = extractOdds(bookmakers, homeTeam)
    % Extract best odds from bookmakers

    spread = [];
    total = [];
    homeML = [];
    awayML = [];

    if isempty(bookmakers)
        return;
    end

    % Use first available bookmaker with complete data
    for i = 1:length(bookmakers)
        book = bookmakers(i);

        for j = 1:length(book.markets)
            market = book.markets(j);

            switch market.key
                case 'spreads'
                    if isempty(spread)
                        for k = 1:length(market.outcomes)
                            if strcmp(market.outcomes(k).name, homeTeam)
                                spread = market.outcomes(k).point;
                            end
                        end
                    end

                case 'totals'
                    if isempty(total)
                        total = market.outcomes(1).point;
                    end

                case 'h2h'
                    for k = 1:length(market.outcomes)
                        if strcmp(market.outcomes(k).name, homeTeam)
                            if isempty(homeML)
                                homeML = market.outcomes(k).price;
                            end
                        else
                            if isempty(awayML)
                                awayML = market.outcomes(k).price;
                            end
                        end
                    end
            end
        end
    end
end

function displayAnalysis(analysis)
    % Display game analysis with enhanced metrics

    % Parse time
    try
        gameTime = datetime(analysis.startTime, 'InputFormat', 'yyyy-MM-dd''T''HH:mm:ss''Z''', 'TimeZone', 'UTC');
        gameTime.TimeZone = 'America/New_York';
        timeStr = datestr(gameTime, 'HH:MM PM');
    catch
        timeStr = 'TBD';
    end

    fprintf('\n--------------------------------------------\n');
    fprintf('%s @ %s (%s ET)\n', analysis.awayTeam, analysis.homeTeam, timeStr);
    fprintf('--------------------------------------------\n');

    % Team stats with enhanced metrics
    fprintf('\nTeam Efficiency Ratings:\n');
    fprintf('  %-20s  AdjO: %.1f  AdjD: %.1f  (Rank: %d)\n', ...
        analysis.awayTeam, analysis.awayAdjO, analysis.awayAdjD, analysis.awayRank);
    fprintf('  %-20s  AdjO: %.1f  AdjD: %.1f  (Rank: %d)\n', ...
        analysis.homeTeam, analysis.homeAdjO, analysis.homeAdjD, analysis.homeRank);

    % Get short team names for display (first word or abbreviation)
    awayShort = getShortName(analysis.awayTeam);
    homeShort = getShortName(analysis.homeTeam);

    % Enhanced metrics display
    fprintf('\nAdvanced Factors:\n');
    fprintf('  SOS:       %-12s %.2f | %-12s %.2f\n', awayShort, analysis.awaySOS, homeShort, analysis.homeSOS);
    fprintf('  Luck:      %-12s %+.2f | %-12s %+.2f\n', awayShort, analysis.awayLuck, homeShort, analysis.homeLuck);
    fprintf('  Last 10:   %-12s %+.1f | %-12s %+.1f\n', awayShort, analysis.awayLast10, homeShort, analysis.homeLast10);
    fprintf('  HCA (pts): %-12s %+.1f | %-12s %+.1f\n', homeShort, analysis.homeCourtAdj, awayShort, analysis.roadAdj);

    % Quadrant records if available
    if isfield(analysis, 'awayQ1') && ~isempty(analysis.awayQ1)
        fprintf('  Q1 Record: %-12s %s | %-12s %s\n', awayShort, analysis.awayQ1, homeShort, analysis.homeQ1);
        fprintf('  Q2 Record: %-12s %s | %-12s %s\n', awayShort, analysis.awayQ2, homeShort, analysis.homeQ2);
    end

    % Momentum/streak
    if isfield(analysis, 'awayStreak')
        fprintf('  Momentum:  %-12s %+.1f | %-12s %+.1f\n', awayShort, analysis.awayStreak, homeShort, analysis.homeStreak);
    end

    % Barthag (power rating)
    if isfield(analysis, 'awayBarthag') && analysis.awayBarthag > 0
        fprintf('  Barthag:   %-12s %.3f | %-12s %.3f\n', awayShort, analysis.awayBarthag, homeShort, analysis.homeBarthag);
    end

    % Predictions
    fprintf('\nModel Prediction:\n');
    fprintf('  %s: %.1f pts\n', analysis.awayTeam, analysis.predictedAway);
    fprintf('  %s: %.1f pts\n', analysis.homeTeam, analysis.predictedHome);
    fprintf('  Predicted Spread: %s %+.1f\n', analysis.homeTeam, analysis.predictedSpread);
    fprintf('  Predicted Total: %.1f\n', analysis.predictedTotal);

    % Betting lines
    fprintf('\nBetting Lines:\n');
    fprintf('  Spread: %s %+.1f\n', analysis.homeTeam, analysis.bettingSpread);
    fprintf('  Total: %.1f\n', analysis.bettingTotal);
    if ~isempty(analysis.homeML)
        fprintf('  Moneyline: %s %+d / %s %+d\n', ...
            analysis.homeTeam, analysis.homeML, analysis.awayTeam, analysis.awayML);
    end

    % Edge analysis
    fprintf('\nEdge Analysis:\n');
    fprintf('  Spread Edge: %+.1f pts ', analysis.spreadEdge);
    if analysis.spreadEdge > 0
        fprintf('(Model likes %s more)\n', analysis.awayTeam);
    else
        fprintf('(Model likes %s more)\n', analysis.homeTeam);
    end
    fprintf('  Total Edge: %+.1f pts ', analysis.totalEdge);
    if analysis.totalEdge > 0
        fprintf('(Model predicts OVER)\n');
    else
        fprintf('(Model predicts UNDER)\n');
    end

    % Value bet indicator
    if analysis.hasValue
        fprintf('\n  *** VALUE BET: %s ***\n', analysis.recommendation);
        fprintf('  *** Confidence: %s ***\n', analysis.confidence);
    end
end

function shortName = getShortName(fullName)
    % Extract short team name for display (max 12 chars)
    % "BYU Cougars" -> "BYU"
    % "North Carolina Tar Heels" -> "UNC"
    % "Michigan State Spartans" -> "Mich St"

    % Common abbreviations
    abbrevMap = containers.Map({...
        'North Carolina', 'North Carolina Tar Heels', ...
        'Michigan State', 'Michigan State Spartans', ...
        'Ohio State', 'Ohio State Buckeyes', ...
        'Penn State', 'Penn State Nittany Lions', ...
        'Iowa State', 'Iowa State Cyclones', ...
        'Kansas State', 'Kansas State Wildcats', ...
        'Oklahoma State', 'Oklahoma State Cowboys', ...
        'Mississippi State', 'Mississippi State Bulldogs', ...
        'Arizona State', 'Arizona State Sun Devils', ...
        'Florida State', 'Florida State Seminoles', ...
        'Texas A&M', 'Texas A&M Aggies', ...
        'Texas Tech', 'Texas Tech Red Raiders', ...
        'Virginia Tech', 'Virginia Tech Hokies', ...
        'Wake Forest', 'Wake Forest Demon Deacons', ...
        'Boston College', 'Boston College Eagles', ...
        'Georgia Tech', 'Georgia Tech Yellow Jackets', ...
        'Notre Dame', 'Notre Dame Fighting Irish', ...
        'West Virginia', 'West Virginia Mountaineers', ...
        'Ole Miss', 'Ole Miss Rebels'}, ...
        {'UNC', 'UNC', 'Mich St', 'Mich St', 'Ohio St', 'Ohio St', ...
         'Penn St', 'Penn St', 'Iowa St', 'Iowa St', 'Kansas St', 'Kansas St', ...
         'Okla St', 'Okla St', 'Miss St', 'Miss St', 'ASU', 'ASU', ...
         'FSU', 'FSU', 'Texas A&M', 'Texas A&M', 'Texas Tech', 'Texas Tech', ...
         'Va Tech', 'Va Tech', 'Wake', 'Wake', 'BC', 'BC', 'Ga Tech', 'Ga Tech', ...
         'Notre Dame', 'Notre Dame', 'WVU', 'WVU', 'Ole Miss', 'Ole Miss'});

    % Check for known abbreviations
    if isKey(abbrevMap, fullName)
        shortName = abbrevMap(fullName);
        return;
    end

    % Remove common suffixes
    shortName = regexprep(fullName, '\s+(Wildcats|Badgers|Wolverines|Bulldogs|Tigers|Bears|Cougars|Eagles|Hawks|Cardinals|Cavaliers|Hokies|Blue Devils|Orange|Panthers|Hurricanes|Boilermakers|Hoosiers|Hawkeyes|Spartans|Buckeyes|Bruins|Trojans|Ducks|Huskies|Razorbacks|Rebels|Crimson Tide|Volunteers|Gators|Jayhawks|Cyclones|Cowboys|Sooners|Longhorns|Aggies|Red Raiders|Horned Frogs|Mountaineers|Golden Eagles|Musketeers|Hoyas|Friars|Pirates|Red Storm|Bluejays|Utes|Buffaloes|Sun Devils|Beavers|Cardinal|Golden Bears|Demon Deacons|Tar Heels|Fighting Irish|Yellow Jackets|Seminoles|Terrapins|Scarlet Knights|Nittany Lions|Golden Gophers|Cornhuskers)$', '', 'ignorecase');

    % Truncate if still too long
    if length(shortName) > 12
        words = strsplit(shortName);
        if length(words) >= 2
            % Use first word only
            shortName = words{1};
        else
            shortName = shortName(1:12);
        end
    end

    shortName = strtrim(shortName);
end

function checkYesterdayResults()
    % Check yesterday's results by reading from yesterday's CSV output

    scriptDir = fileparts(mfilename('fullpath'));
    yesterday = datestr(now - 1, 'mm-dd-yy');
    yesterdayFull = datestr(now - 1, 'yyyy-mm-dd');

    % Find yesterday's CSV file
    csvFile = fullfile(scriptDir, sprintf('BetResults(%s).csv', yesterday));

    if ~isfile(csvFile)
        return;  % No CSV for yesterday
    end

    % Read the CSV
    try
        data = readtable(csvFile, 'TextType', 'string', 'Delimiter', ',');
    catch
        return;  % Could not read CSV
    end

    if isempty(data) || height(data) == 0
        return;
    end

    % Filter to only rows with spread bets (non-empty confidence that's not just for over/under)
    spreadBets = {};
    for i = 1:height(data)
        rec = char(data.Recommendation(i));
        conf = char(data.Confidence(i));

        % Check if there's a spread bet (contains team name with +/- line, not just OVER/UNDER)
        hasSpreadBet = ~isempty(regexp(rec, '^[A-Za-z].*[+-]\d', 'once'));

        if hasSpreadBet && ~isempty(conf) && ~strcmpi(conf, 'Low')
            bet = struct();
            bet.awayTeam = char(data.AwayTeam(i));
            bet.homeTeam = char(data.HomeTeam(i));
            bet.recommendation = rec;
            bet.confidence = conf;
            bet.bettingSpread = data.BettingSpread(i);
            spreadBets{end+1} = bet; %#ok<AGROW>
        end
    end

    if isempty(spreadBets)
        return;  % No spread bets yesterday
    end

    fprintf('============================================\n');
    fprintf('        YESTERDAY''S RESULTS (%s)\n', yesterdayFull);
    fprintf('============================================\n\n');

    % Track results by confidence
    results = struct('confidence', {}, 'bet', {}, 'result', {}, 'win', {});

    for i = 1:length(spreadBets)
        bet = spreadBets{i};

        % Fetch actual score
        [awayScore, homeScore, gameFinished] = fetchYesterdayScore(bet.awayTeam, bet.homeTeam);

        if ~gameFinished
            fprintf('%s @ %s: Game not finished\n\n', ...
                getResultShortName(bet.awayTeam), getResultShortName(bet.homeTeam));
            continue;
        end

        % Parse the recommendation to get the bet
        % Format: "Team Name +/-X.X" or "Team Name +/-X.X | OVER/UNDER Y.Y"
        rec = bet.recommendation;

        % Extract spread part (before any |)
        spreadPart = strtrim(regexp(rec, '^[^|]+', 'match', 'once'));

        % Parse team and line from spread part
        % Match: "Team Name +X.X" or "Team Name -X.X"
        tokens = regexp(spreadPart, '(.+?)\s+([+-][\d.]+)$', 'tokens');

        if isempty(tokens)
            continue;
        end

        betTeam = strtrim(tokens{1}{1});
        betLine = str2double(tokens{1}{2});

        % Determine if bet was on home or away team
        if contains(lower(betTeam), lower(getResultShortName(bet.homeTeam)))
            % Bet on home team
            betDisplay = sprintf('%s %+.1f', getResultShortName(bet.homeTeam), betLine);
            % Home covers if: homeScore + line > awayScore
            covered = (homeScore + betLine) > awayScore;
        else
            % Bet on away team
            betDisplay = sprintf('%s %+.1f', getResultShortName(bet.awayTeam), betLine);
            % Away covers if: awayScore + line > homeScore
            covered = (awayScore + betLine) > homeScore;
        end

        resultStr = ternaryResult(covered, 'WIN', 'LOSS');

        % Store result
        idx = length(results) + 1;
        results(idx).confidence = bet.confidence;
        results(idx).bet = betDisplay;
        results(idx).result = resultStr;
        results(idx).win = covered;

        % Display
        fprintf('%s @ %s: %d-%d [%s]\n', ...
            getResultShortName(bet.awayTeam), getResultShortName(bet.homeTeam), ...
            awayScore, homeScore, bet.confidence);
        fprintf('  Spread: %s -> %s\n\n', betDisplay, resultStr);
    end

    % Show summary by confidence
    if ~isempty(results)
        fprintf('--- Yesterday''s Spread Record by Confidence ---\n\n');

        confLevels = {'High', 'Medium'};
        totalWins = 0;
        totalBets = 0;

        for c = 1:length(confLevels)
            conf = confLevels{c};
            confResults = results(strcmp({results.confidence}, conf));

            if ~isempty(confResults)
                wins = sum([confResults.win]);
                bets = length(confResults);
                totalWins = totalWins + wins;
                totalBets = totalBets + bets;

                fprintf('%s: %d-%d (%.1f%%)\n', conf, wins, bets - wins, 100*wins/bets);
            end
        end

        if totalBets > 0
            fprintf('\nTOTAL: %d-%d (%.1f%%)\n', totalWins, totalBets - totalWins, 100*totalWins/totalBets);
        end
    end

    fprintf('\n');
end

function [awayScore, homeScore, finished] = fetchYesterdayScore(awayTeam, homeTeam)
    % Fetch scores from ESPN's free API (no API key needed)
    awayScore = 0;
    homeScore = 0;
    finished = false;

    try
        % ESPN scoreboard API - free, no key required
        yesterday = datestr(now - 1, 'yyyymmdd');
        url = sprintf('https://site.api.espn.com/apis/site/v2/sports/basketball/mens-college-basketball/scoreboard?dates=%s', yesterday);
        options = weboptions('Timeout', 15, 'ContentType', 'json');
        data = webread(url, options);

        if ~isfield(data, 'events') || isempty(data.events)
            return;
        end

        awayShort = lower(getResultShortName(awayTeam));
        homeShort = lower(getResultShortName(homeTeam));

        for i = 1:length(data.events)
            event = data.events(i);

            % Check if game is final
            if ~isfield(event, 'status') || ~strcmp(event.status.type.name, 'STATUS_FINAL')
                continue;
            end

            if ~isfield(event, 'competitions') || isempty(event.competitions)
                continue;
            end

            comp = event.competitions(1);
            if ~isfield(comp, 'competitors') || length(comp.competitors) < 2
                continue;
            end

            % Get team names and scores
            gameHome = '';
            gameAway = '';
            gameHomeScore = 0;
            gameAwayScore = 0;

            for j = 1:length(comp.competitors)
                team = comp.competitors(j);
                teamName = lower(team.team.displayName);
                teamScore = str2double(team.score);

                if strcmp(team.homeAway, 'home')
                    gameHome = teamName;
                    gameHomeScore = teamScore;
                else
                    gameAway = teamName;
                    gameAwayScore = teamScore;
                end
            end

            % Check if this is our game
            if (contains(gameAway, awayShort) || contains(awayShort, gameAway)) && ...
               (contains(gameHome, homeShort) || contains(homeShort, gameHome))
                awayScore = gameAwayScore;
                homeScore = gameHomeScore;
                finished = true;
                return;
            end
        end
    catch
        % Silently fail
    end
end

function result = ternaryResult(condition, trueVal, falseVal)
    if condition
        result = trueVal;
    else
        result = falseVal;
    end
end

function shortName = getResultShortName(fullName)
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

function logPredictions(valueBets)
    % Log today's predictions for tracking results

    if isempty(valueBets)
        return;
    end

    logFile = fullfile(fileparts(mfilename('fullpath')), 'betPredictionLog.mat');
    today = datestr(now, 'yyyy-mm-dd');

    % Load existing predictions or create new
    if isfile(logFile)
        saved = load(logFile);
        predictions = saved.predictions;
    else
        predictions = struct('date', {}, 'awayTeam', {}, 'homeTeam', {}, ...
                            'predictedSpread', {}, 'bettingSpread', {}, ...
                            'predictedTotal', {}, 'bettingTotal', {}, ...
                            'recommendation', {}, 'confidence', {}, ...
                            'timestamp', {});
    end

    newCount = 0;

    for i = 1:length(valueBets)
        vb = valueBets{i};

        % Check if already logged today
        alreadyLogged = false;
        for j = 1:length(predictions)
            if strcmp(predictions(j).date, today) && ...
               strcmp(predictions(j).awayTeam, vb.awayTeam) && ...
               strcmp(predictions(j).homeTeam, vb.homeTeam)
                alreadyLogged = true;
                break;
            end
        end

        if ~alreadyLogged
            idx = length(predictions) + 1;
            predictions(idx).date = today;
            predictions(idx).awayTeam = vb.awayTeam;
            predictions(idx).homeTeam = vb.homeTeam;
            predictions(idx).predictedSpread = vb.predictedSpread;
            predictions(idx).bettingSpread = vb.bettingSpread;
            predictions(idx).predictedTotal = vb.predictedTotal;
            predictions(idx).bettingTotal = vb.bettingTotal;
            predictions(idx).recommendation = vb.recommendation;
            predictions(idx).confidence = vb.confidence;
            predictions(idx).timestamp = datestr(now, 'yyyy-mm-dd HH:MM:SS');
            newCount = newCount + 1;
        end
    end

    if newCount > 0
        save(logFile, 'predictions');
        fprintf('\nLogged %d predictions for tracking.\n', newCount);
    end
end
