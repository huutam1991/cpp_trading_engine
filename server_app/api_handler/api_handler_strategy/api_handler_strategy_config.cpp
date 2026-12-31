#include <api_handler/api_handler_strategy/api_handler_strategy_config.h>
#include <strategy/strategy_manager.h>

#include <json/json.h>

APIHandlerStrategyConfig::APIHandlerStrategyConfig(HttpRequest* request) : APIHandler(request)
{
    m_need_check_authentication = true;
    add_mandatory_params({"strategy_name"});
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

        // Check if instruments and accounts are not null
        if (!config.has_field("instruments") || !config.has_field("accounts"))
        {
            response["data"] = config;
            response["msg"] = "instruments and accounts must not be null";
            response["status_code"] = OK_200;
            response["error"] = true;
            co_return HttpResponse(OK_200, response);
        }
        else
        {
            Json instruments = config["instruments"];
            Json accounts = config["accounts"];

            bool has_null_instrument = false;
            for (const auto& instrument : instruments.array())
            {
                if (instrument == nullptr)
                {
                    has_null_instrument = true;
                }
            }

            bool has_null_account = false;
            for (const auto& account : accounts.array())
            {
                if (account == nullptr)
                {
                    has_null_account = true;
                }
            }

            if (has_null_instrument || has_null_account)
            {
                response["data"] = config;
                response["msg"] = "instruments and accounts must not be null";
                response["status_code"] = OK_200;
                response["error"] = true;
                co_return HttpResponse(OK_200, response);
            }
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