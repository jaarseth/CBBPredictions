function setupOddsApi()
% SETUPODDSAPI - Helper to set up your Odds API key
%
% This will save your API key to a file for use by sportsBettingLines.m
% Get a free API key at: https://the-odds-api.com/

    fprintf('=== Odds API Setup ===\n\n');
    fprintf('To use the sports betting lines scraper, you need a free API key.\n');
    fprintf('1. Go to: https://the-odds-api.com/\n');
    fprintf('2. Click "Get API Key" (free tier gives 500 requests/month)\n');
    fprintf('3. Enter your API key below:\n\n');

    apiKey = input('API Key: ', 's');

    if isempty(apiKey)
        fprintf('No API key entered. Setup cancelled.\n');
        return;
    end

    % Save to file
    keyFile = fullfile(fileparts(mfilename('fullpath')), 'odds_api_key.txt');

    fid = fopen(keyFile, 'w');
    if fid == -1
        error('Could not create API key file.');
    end
    fprintf(fid, '%s', strtrim(apiKey));
    fclose(fid);

    fprintf('\nAPI key saved to: %s\n', keyFile);
    fprintf('You can now run: sportsBettingLines()\n');
end
