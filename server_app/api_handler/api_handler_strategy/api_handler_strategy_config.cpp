#include <api_handler/api_handler_strategy/api_handler_strategy_config.h>
#include <strategy/strategy_manager.h>
#include <account/account_manager.h>

#include <json/json.h>

APIHandlerStrategyConfig::APIHandlerStrategyConfig(HttpRequest* request) : APIHandler(request)
{
    m_need_check_authentication = true;
    add_mandatory_params({"strategy_name"});
}

std::expected<void, std::string> APIHandlerStrategyConfig::check_valid_instrument(Json& data)
{
    if (!data.has_field("instruments"))
    {
        return std::unexpected("instruments must not be null");
    }

    for (const auto& instrument : data["instruments"].array())
    {
        if (instrument == nullptr)
        {
            return std::unexpected("instruments must not be null");
        }
    }

    return {};
}

std::expected<void, std::string> APIHandlerStrategyConfig::check_valid_account(Json& data)
{
    if (!data.has_field("accounts"))
    {
        return std::unexpected("accounts must not be null");
    }

    for (const auto& account : data["accounts"].array())
    {
        if (account == nullptr)
        {
            return std::unexpected("accounts must not be null");
        }
    }

    auto accounts = data["accounts"].array();
    for (size_t i = 0; i < accounts.size(); i++)
    {
        Json account = accounts[i];
        if (AccountManager::is_actived_account(account.get_string_value()) == false)
        {
            account.set_is_string_format(false);
            return std::unexpected("account [" + account.get_string_value() + "] is not active");
        }
    }

    return {};
}

Task<HttpResponse> APIHandlerStrategyConfig::child_handle()
{
    Json response;
    std::string strategy_name = m_request->get_query_param("strategy_name");

    // GET
    if (m_request->get_request_method() == RequestMethod::GET)
    {
        Json config = StrategyManager::instance().get_config_by_strategy(strategy_name);

        if (config.has_field("code") == false)
        {
            response["data"] = config;
            response["msg"] = "";
            response["status_code"] = OK_200;
            response["error"] = false;
        }
        else
        {
            response["data"] = {};
            response["msg"] = config;
            response["status_code"] = OK_200;
            response["error"] = true;
        }

    }
    // POST
    else
    {
        Json config_data = m_request->get_body_json();
        Json config = Json::parse(config_data.get_string_value());

        // Check valid instruments
        auto instrument_check_result = check_valid_instrument(config);
        if (!instrument_check_result.has_value())
        {
            response["data"] = config;
            response["msg"] = instrument_check_result.error();
            response["status_code"] = OK_200;
            response["error"] = true;
            co_return HttpResponse(OK_200, response);
        }

        // Check valid accounts
        auto account_check_result = check_valid_account(config);
        if (!account_check_result.has_value())
        {
            response["data"] = config;
            response["msg"] = account_check_result.error();
            response["status_code"] = OK_200;
            response["error"] = true;
            co_return HttpResponse(OK_200, response);
        }

        Json update_result = StrategyManager::instance().update_config_by_strategy(strategy_name, config);

        if (update_result.has_field("code") && (int)update_result["code"] < 0)
        {
            response["data"] = config;
            response["msg"] = update_result;
            response["status_code"] = OK_200;
            response["error"] = true;
        }
        else
        {
            response["data"] = config;
            response["msg"] = "update config for strategy [" + strategy_name + "] successfully";
            response["status_code"] = OK_200;
            response["error"] = false;
        }
    }

    co_return HttpResponse(OK_200, response);;
}